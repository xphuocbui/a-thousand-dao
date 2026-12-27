//! Standalone Spirit Beast compiler and beast family/hook helpers split from
//! `fight_compile_gear.rs` so every file stays `<= 780` LOC (`RC505-P0-21`, `RC505-P1-40`, `RC505-P2-14`).

use serde_json::{Value, json};
use sim_combat::compiler::constants::data_val_to_json;
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::cultivation::ladder;

use super::fight_companions::SCOPE_TO_ENGINE;
use super::fight_compile_extra::is_combat_element;
use super::fight_compile_gear::{cfg_f, cfg_f_vec};
use crate::views::extract_root_state;
use sim_core::PlaceId;
use sim_data::ItemRecord;
use sim_rules::character::stat_sheet::{SheetContext, build_with_context};
use sim_state::{WorldDb, parse_prefixed_id};

pub(super) fn has_active_pen(db: &WorldDb, person: &PersonRecord) -> bool {
    let Some(home_id) = person.home_id.as_deref().filter(|s| !s.is_empty()) else {
        return false;
    };
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", home_id) else {
        return false;
    };
    let Some(qi) = db
        .places
        .get(pl_id)
        .and_then(|p| p.qi.as_ref())
        .and_then(Value::as_object)
    else {
        return false;
    };
    let home_rec = qi
        .get("abode")
        .and_then(Value::as_object)
        .filter(|ab| {
            ab.get("owner").and_then(Value::as_str) == Some(person.id.as_str())
                && matches!(
                    ab.get("state").and_then(Value::as_str).unwrap_or("open"),
                    "open" | "claimed"
                )
        })
        .or_else(|| {
            qi.get("residences")
                .and_then(Value::as_object)
                .and_then(|r| r.get(&person.id))
                .and_then(Value::as_object)
                .filter(|m| !m.is_empty())
        });
    let Some(hrec) = home_rec else {
        return false;
    };
    if hrec
        .get("dormant")
        .and_then(Value::as_array)
        .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some("w:beast_pen")))
    {
        return false;
    }
    qi.get("layer1")
        .and_then(Value::as_object)
        .and_then(|l1| l1.get(&person.id))
        .and_then(Value::as_object)
        .and_then(|mine| mine.get("beast_pen"))
        .and_then(Value::as_object)
        .is_some_and(|ed| {
            !ed.get("left").and_then(Value::as_bool).unwrap_or(false)
                && ed.get("level").and_then(Value::as_i64).unwrap_or(0) > 0
        })
}

fn pack_resonance_set(gd: &GameData, elem: &str) -> Vec<String> {
    if elem.is_empty() {
        return Vec::new();
    }
    let mut out = vec![elem.to_owned()];
    if let Some(list) = gd
        .creatures_linh_thu
        .config
        .get("variant_constituents")
        .and_then(DataVal::as_map)
        .and_then(|m| m.get(elem))
        .and_then(DataVal::as_list)
    {
        for v in list {
            if let Some(s) = v.as_str().filter(|s| !s.is_empty())
                && !out.iter().any(|x| x == s)
            {
                out.push(s.to_owned());
            }
        }
    }
    out
}

pub(super) fn has_pack_resonance(
    gd: &GameData,
    col_tier: i64,
    sp_el: &str,
    active_beasts: &[(i64, String)],
) -> bool {
    if sp_el.is_empty() || active_beasts.is_empty() {
        return false;
    }
    let sp_set = pack_resonance_set(gd, sp_el);
    let min_beast_realm = (col_tier - 1).max(0);
    active_beasts.iter().any(|(b_realm, b_el)| {
        *b_realm >= min_beast_realm
            && !b_el.is_empty()
            && pack_resonance_set(gd, b_el)
                .iter()
                .any(|k| sp_set.iter().any(|s| s == k))
    })
}

pub(super) fn load_for_count(n_deploy: u64, unit_load_eff: f64) -> i64 {
    if n_deploy == 0 {
        0
    } else {
        gmath::ceili((n_deploy as f64) * unit_load_eff - 1e-9).max(1)
    }
}

/// Minimal fallback build JSON when `gd.combat_arts` is empty.
#[must_use]
pub(super) fn minimal_sim_build_json(person: &PersonRecord, gd: &GameData) -> Value {
    let elem = crate::views::primary_element(person);
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let realm = person.realm_index.clamp(0, max_r);
    let sheet = build_with_context(gd, person, &SheetContext::default(), &[]);
    json!({
        "name": person.name,
        "realm": realm,
        "M": 3.0 + realm as f64,
        "n_body": (1.0 + (person.level.max(0) as f64) * 0.02 + sheet.total("khi_huyet_pct") * 0.01).max(0.25),
        "n_qi": (1.0 + (person.level.max(0) as f64) * 0.02 + sheet.total("linh_luc_pct") * 0.01).max(0.25),
        "crit": (0.05 + sheet.total("crit_chance_pct") * 0.01).clamp(0.0, 0.9),
        "evade": (sheet.total("evade_pct") * 0.01).clamp(0.0, 0.75),
        "stage_mult": ladder::stage_mult(gd, person.stage),
        "arts": [{ "name": "basic_strike", "c": 1.2, "cost": 0.02, "cd": 1.5, "element": elem, "dtype": "phys" }],
    })
}

/// Returns `true` when `it` is a live combat-worn artifact (`Flesh Beats Treasure`, `RC505-P2-14`).
#[must_use]
pub(super) fn is_combat_worn_gear(gd: &GameData, it: &ItemRecord) -> bool {
    let bk = it.base.as_deref().unwrap_or("");
    if let Some(bd) = gd.combat_bases.get_by_key(bk) {
        return bd.roles.iter().any(|r| {
            matches!(
                r.as_str(),
                "weapon" | "body_gear" | "ward_gear" | "ring" | "necklace" | "utility"
            )
        });
    }
    it.kind.as_deref() == Some("artifact") && it.attack.unwrap_or(0.0) > 0.0
}

/// Filters `body_as_l3` effects out when custom non-named gear is worn.
pub(super) fn strip_body_as_l3_if_worn(
    has_worn_gear: bool,
    gd: &GameData,
    tech_effects: &mut Vec<Value>,
    held_effects: &mut Vec<String>,
) {
    if !has_worn_gear {
        return;
    }
    let is_bl3 = |raw: &str| {
        let short = raw.split(" (").next().unwrap_or(raw).trim();
        gd.combat_effects
            .get_by_key(short)
            .is_some_and(|e| e.body_as_l3)
    };
    tech_effects.retain(|v| v.as_str().is_none_or(|s| !is_bl3(s)));
    held_effects.retain(|s| !is_bl3(s));
}

/// Infers a beast's `family_id` from `family_inference_order` and `match_tags`
/// (`companion_rules.gd:214-224`).
#[must_use]
pub(super) fn infer_beast_family(b_cfg: &OrdMap<String, DataVal>, tags: &[String]) -> String {
    let Some(fams) = b_cfg.get("beast_families").and_then(DataVal::as_map) else {
        return String::new();
    };
    let order: Vec<String> = b_cfg
        .get("family_inference_order")
        .and_then(DataVal::as_list)
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_else(|| fams.keys().cloned().collect());
    for fid in order {
        let Some(fdef) = fams.get(&fid) else {
            continue;
        };
        if let Some(mtags) = fdef.get("match_tags").and_then(DataVal::as_list)
            && mtags
                .iter()
                .filter_map(DataVal::as_str)
                .any(|mt| tags.iter().any(|t| t == mt))
        {
            return fid;
        }
    }
    String::new()
}

/// Compiles `beast_families[fid].hooks` inline effects (`fighter_compiler.gd:2663-2753`).
#[must_use]
pub(super) fn compile_beast_hooks(
    b_cfg: &OrdMap<String, DataVal>,
    fdef: Option<&DataVal>,
    eng_el: &str,
    primary_vi: &str,
    comp_id: &str,
    scale: f64,
) -> Vec<Value> {
    let Some(hooks_map) = fdef.and_then(|d| d.get("hooks")).and_then(DataVal::as_map) else {
        return Vec::new();
    };
    let min_thresh = cfg_f(b_cfg, "hook_min_threshold", 0.10);
    let el_map = b_cfg
        .get("element_stack_map")
        .and_then(DataVal::as_map)
        .and_then(|m| m.get(eng_el))
        .and_then(DataVal::as_map);
    let hooks = hooks_map
        .get(primary_vi)
        .or_else(|| hooks_map.get("default"))
        .and_then(DataVal::as_list);
    let Some(list) = hooks else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for raw_h in list {
        let Some(hook) = raw_h.as_map() else {
            continue;
        };
        let Some(actions) = hook.get("do").and_then(DataVal::as_list) else {
            continue;
        };
        let scaled_do = compile_hook_actions(actions, el_map, scale, min_thresh);
        if scaled_do.is_empty() {
            continue;
        }
        let slot = hook.get("slot").and_then(DataVal::as_str).unwrap_or("a");
        let on = hook
            .get("on")
            .and_then(DataVal::as_str)
            .unwrap_or("hit_landed");
        let limit = hook
            .get("limit")
            .map_or_else(|| json!({ "per_pulse": 1 }), data_val_to_json);
        out.push(json!({
            "id": format!("{comp_id}:{slot}"),
            "on": on,
            "filter": { "tags": [comp_id] },
            "limit": limit,
            "do": scaled_do,
        }));
    }
    out
}

/// Compiles `creatures_linh_trung.species[sid].hooks` inline effects (`fighter_compiler.gd:2758-2822`, `RC505-P0-22`).
#[must_use]
pub(super) fn compile_insect_hooks(
    i_cfg: &OrdMap<String, DataVal>,
    sp_def: &DataVal,
    comp_id: &str,
    p_scale: f64,
) -> Vec<Value> {
    let Some(hooks) = sp_def.get("hooks").and_then(DataVal::as_list) else {
        return Vec::new();
    };
    let min_thresh = cfg_f(i_cfg, "payload_min_threshold", 0.10);
    let mut out = Vec::new();
    for raw_h in hooks {
        let Some(hook) = raw_h.as_map() else {
            continue;
        };
        let Some(actions) = hook.get("do").and_then(DataVal::as_list) else {
            continue;
        };
        let mut scaled_do = Vec::new();
        for raw_act in actions {
            let Some(act) = raw_act.as_map().filter(|m| m.len() == 1) else {
                continue;
            };
            let Some((verb, arg_dv)) = act.iter().next() else {
                continue;
            };
            let Some(arg) = arg_dv.as_map() else {
                continue;
            };
            match verb.as_str() {
                "stacks" => {
                    let n_val =
                        ((arg.get("n").and_then(DataVal::as_f64).unwrap_or(0.0) * p_scale * 100.0)
                            + 1e-9)
                            .floor()
                            / 100.0;
                    if n_val < min_thresh {
                        continue;
                    }
                    scaled_do.push(json!({
                        "stacks": {
                            "el": arg.get("el").and_then(DataVal::as_str).unwrap_or(""),
                            "n": n_val,
                            "for": arg.get("for").and_then(DataVal::as_f64).unwrap_or(4.0),
                            "side": arg.get("side").and_then(DataVal::as_str).unwrap_or("foe"),
                            "kind": arg.get("kind").and_then(DataVal::as_str).unwrap_or("debuff"),
                        }
                    }));
                }
                "status" => {
                    let raw_ch =
                        arg.get("chance").and_then(DataVal::as_f64).unwrap_or(1.0) * p_scale;
                    if raw_ch < min_thresh {
                        continue;
                    }
                    scaled_do.push(json!({
                        "status": {
                            "id": arg.get("id").and_then(DataVal::as_str).unwrap_or(""),
                            "stacks": arg.get("stacks").and_then(DataVal::as_i64).unwrap_or(1),
                            "dur": arg.get("dur").and_then(DataVal::as_i64).unwrap_or(3),
                            "chance": raw_ch.clamp(0.05, 0.95),
                            "side": arg.get("side").and_then(DataVal::as_str).unwrap_or("foe"),
                        }
                    }));
                }
                "burn_qi" => {
                    let bq_share =
                        arg.get("share").and_then(DataVal::as_f64).unwrap_or(0.0) * p_scale;
                    if bq_share <= 0.0 {
                        continue;
                    }
                    let mut bq_out = serde_json::Map::new();
                    bq_out.insert(
                        "of".to_owned(),
                        json!(arg.get("of").and_then(DataVal::as_str).unwrap_or("qi_max")),
                    );
                    bq_out.insert("share".to_owned(), json!(bq_share));
                    if let Some(to_self) = arg.get("to_self").and_then(DataVal::as_f64) {
                        bq_out.insert("to_self".to_owned(), json!(to_self));
                    }
                    scaled_do.push(json!({ "burn_qi": Value::Object(bq_out) }));
                }
                "heal" => {
                    let h_of = arg.get("of").and_then(DataVal::as_str).unwrap_or("amount");
                    let mut h_share = arg.get("share").and_then(DataVal::as_f64).unwrap_or(0.0);
                    if h_of != "amount" {
                        h_share = (h_share * p_scale * 10_000.0).round() / 10_000.0;
                    }
                    if h_share <= 0.0 {
                        continue;
                    }
                    scaled_do.push(json!({ "heal": { "of": h_of, "share": h_share } }));
                }
                _ => {}
            }
        }
        if scaled_do.is_empty() {
            continue;
        }
        let slot = hook.get("slot").and_then(DataVal::as_str).unwrap_or("a");
        let on = hook
            .get("on")
            .and_then(DataVal::as_str)
            .unwrap_or("hit_landed");
        let limit = hook
            .get("limit")
            .map_or_else(|| json!({ "per_pulse": 1 }), data_val_to_json);
        out.push(json!({
            "id": format!("{comp_id}:{slot}"),
            "on": on,
            "filter": { "tags": [comp_id] },
            "limit": limit,
            "do": scaled_do,
        }));
    }
    out
}

fn compile_hook_actions(
    actions: &[DataVal],
    el_map: Option<&OrdMap<String, DataVal>>,
    scale: f64,
    min_thresh: f64,
) -> Vec<Value> {
    let mut scaled_do = Vec::new();
    for raw_act in actions {
        let Some(act) = raw_act.as_map().filter(|m| m.len() == 1) else {
            continue;
        };
        let Some((verb, arg_dv)) = act.iter().next() else {
            continue;
        };
        let Some(arg) = arg_dv.as_map() else {
            continue;
        };
        match verb.as_str() {
            "stacks" => {
                let el_from = arg.get("el_from").and_then(DataVal::as_str).unwrap_or("");
                let el = match el_from {
                    "mapped_buff" => el_map
                        .and_then(|m| m.get("buff"))
                        .and_then(DataVal::as_str)
                        .unwrap_or(""),
                    "mapped_debuff" => el_map
                        .and_then(|m| m.get("debuff"))
                        .and_then(DataVal::as_str)
                        .unwrap_or(""),
                    _ => arg.get("el").and_then(DataVal::as_str).unwrap_or(""),
                };
                let n_val =
                    ((arg.get("n").and_then(DataVal::as_f64).unwrap_or(0.0) * scale * 100.0)
                        + 1e-9)
                        .floor()
                        / 100.0;
                if el.is_empty() || n_val < min_thresh {
                    continue;
                }
                scaled_do.push(json!({
                    "stacks": {
                        "el": el,
                        "n": n_val,
                        "for": arg.get("for").and_then(DataVal::as_f64).unwrap_or(4.0),
                        "side": arg.get("side").and_then(DataVal::as_str).unwrap_or("foe"),
                        "kind": arg.get("kind").and_then(DataVal::as_str).unwrap_or("debuff"),
                    }
                }));
            }
            "status" => {
                let raw_ch = arg.get("chance").and_then(DataVal::as_f64).unwrap_or(1.0) * scale;
                if raw_ch < min_thresh {
                    continue;
                }
                scaled_do.push(json!({
                    "status": {
                        "id": arg.get("id").and_then(DataVal::as_str).unwrap_or(""),
                        "stacks": arg.get("stacks").and_then(DataVal::as_i64).unwrap_or(1),
                        "dur": arg.get("dur").and_then(DataVal::as_i64).unwrap_or(3),
                        "chance": raw_ch.clamp(0.05, 0.95),
                        "side": arg.get("side").and_then(DataVal::as_str).unwrap_or("foe"),
                    }
                }));
            }
            "heal" => {
                let sh = ((arg.get("share").and_then(DataVal::as_f64).unwrap_or(0.0) * scale)
                    * 10_000.0)
                    .round()
                    / 10_000.0;
                if sh > 0.0 {
                    scaled_do.push(json!({
                        "heal": {
                            "of": arg.get("of").and_then(DataVal::as_str).unwrap_or("health_max"),
                            "share": sh,
                        }
                    }));
                }
            }
            "gain_qi" => {
                let sh = ((arg.get("share").and_then(DataVal::as_f64).unwrap_or(0.0) * scale)
                    * 10_000.0)
                    .round()
                    / 10_000.0;
                if sh > 0.0 {
                    scaled_do.push(json!({ "gain_qi": { "share": sh } }));
                }
            }
            "shield" => {
                let body = ((arg.get("body").and_then(DataVal::as_f64).unwrap_or(0.0) * scale)
                    * 10_000.0)
                    .round()
                    / 10_000.0;
                if body > 0.0 {
                    scaled_do.push(json!({ "shield": { "body": body } }));
                }
            }
            "mod" => {
                let mut mod_out = serde_json::Map::new();
                let mut has_stat = false;
                for (mk, mv) in arg.iter() {
                    if mk == "for" || mk == "stack" {
                        mod_out.insert(mk.clone(), data_val_to_json(mv));
                    } else if let Some(raw_v) = mv.as_f64() {
                        let scaled = (raw_v * scale * 100.0).round() / 100.0;
                        if scaled.abs() > 1e-9 {
                            mod_out.insert(mk.clone(), json!(scaled));
                            has_stat = true;
                        }
                    }
                }
                if has_stat {
                    scaled_do.push(json!({ "mod": Value::Object(mod_out) }));
                }
            }
            _ => {}
        }
    }
    scaled_do
}

/// Standalone wild/NPC Spirit Beast build file (`fighter_compiler.gd:1410-1535`).
#[must_use]
pub(crate) fn compile_beast_build_file(
    person: &PersonRecord,
    gd: &GameData,
    typ_val: Option<&Value>,
    realm_idx: usize,
) -> Value {
    let b_cfg = &gd.creatures_linh_thu.config;
    let mut btags: Vec<String> = person
        .tags
        .iter()
        .filter_map(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .collect();
    // Prefer typed `PersonRecord::family_id` with legacy `extras` fallback (`RC505-P1-40`).
    let mut fid = person
        .family_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| person.extras.get("family_id").and_then(Value::as_str))
        .unwrap_or("")
        .to_owned();
    if fid.is_empty() && !btags.is_empty() {
        fid = infer_beast_family(b_cfg, &btags);
    }
    let fdef = b_cfg
        .get("beast_families")
        .and_then(DataVal::as_map)
        .and_then(|m| m.get(&fid));
    let root = extract_root_state(person);
    let mut purity = serde_json::Map::new();
    for (el, val) in root
        .elements
        .iter()
        .chain(root.variants.iter())
        .chain(root.road.iter())
    {
        if *val > 0.0
            && let Some((_, eng)) = SCOPE_TO_ENGINE.iter().find(|(vi, _)| *vi == el.as_str())
        {
            purity.insert((*eng).to_owned(), json!(root.purity(el)));
        }
    }
    // RC16-5C-12 (`fighter_compiler.gd:1423-1464`): populate `purity` from `person.root` whenever
    // `person.linh_can` is empty, and resolve primary element via shared `resolve_beast_primary_vi`
    // (`combat.strikes` -> strongest variant -> strongest base element -> `default_element`).
    if purity.is_empty()
        && let Some(root_val) = person.root.as_ref()
    {
        for sub in ["elements", "variants", "road"] {
            if let Some(map) = root_val.get(sub).and_then(Value::as_object) {
                for (el, v) in map {
                    let pv = v.as_f64().unwrap_or(0.0);
                    if pv > 0.0
                        && let Some((_, eng)) =
                            SCOPE_TO_ENGINE.iter().find(|(vi, _)| *vi == el.as_str())
                    {
                        let prev = purity.get(*eng).and_then(Value::as_f64).unwrap_or(0.0);
                        purity.insert((*eng).to_owned(), json!(prev + pv));
                    }
                }
            }
        }
    }
    let primary_vi_owned = super::fight_companions::resolve_beast_primary_vi(person, fdef);
    let mut primary_vi = "";
    let mut eng_el = "";
    if let Some((vi, eng)) = SCOPE_TO_ENGINE
        .iter()
        .find(|(vi, _)| *vi == primary_vi_owned.as_str())
    {
        primary_vi = vi;
        if is_combat_element(eng) {
            eng_el = eng;
        }
    } else if is_combat_element(primary_vi_owned.as_str()) {
        primary_vi = primary_vi_owned.as_str();
        eng_el = primary_vi_owned.as_str();
    }
    if eng_el.is_empty()
        && let Some(def_el) = fdef
            .and_then(|d| d.get("default_element"))
            .and_then(DataVal::as_str)
    {
        primary_vi = def_el;
        eng_el = SCOPE_TO_ENGINE
            .iter()
            .find(|(vi, _)| *vi == def_el)
            .map_or(def_el, |(_, eng)| *eng);
        if !is_combat_element(eng_el) {
            eng_el = "";
        }
    }
    let art_el = if eng_el == "light" { "fire" } else { eng_el };
    let dtype = if eng_el == "metal" || eng_el == "earth" {
        "phys"
    } else if !eng_el.is_empty() {
        gd.combat_engine
            .elem_type
            .get(eng_el)
            .map(String::as_str)
            .or_else(|| {
                fdef.and_then(|d| d.get("default_dtype"))
                    .and_then(DataVal::as_str)
            })
            .unwrap_or("elem")
    } else {
        fdef.and_then(|d| d.get("default_dtype"))
            .and_then(DataVal::as_str)
            .unwrap_or("phys")
    };
    let art_kind = if dtype == "phys" { "phys" } else { "elem" };
    let pm_list = cfg_f_vec(&gd.combat_rules.beast, "power_mult_by_realm", &[]);
    let pm_fallback = cfg_f(&gd.combat_rules.beast, "power_mult", 1.1);
    let power_mult = pm_list.get(realm_idx).copied().unwrap_or(pm_fallback);
    let m_beast = gmath::sqrt(power_mult.max(0.01));
    let mut layers = vec![0.0; 5];
    if let Some(arr) = typ_val
        .and_then(|v| v.get("layers"))
        .and_then(Value::as_array)
    {
        for (i, lv) in arr.iter().enumerate().take(5) {
            layers[i] = lv.as_f64().unwrap_or(0.0);
        }
    }
    let stage_m = ladder::stage_mult(gd, person.stage) * m_beast;
    let n_body = typ_val
        .and_then(|v| v.get("n_body"))
        .and_then(Value::as_f64)
        .unwrap_or(1.0)
        * m_beast;
    let n_qi = typ_val
        .and_then(|v| v.get("n_qi"))
        .and_then(Value::as_f64)
        .unwrap_or(1.0);
    let ws = typ_val
        .and_then(|v| v.get("ward"))
        .and_then(|w| w.get("ws_base"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let bs_cfg = &gd.combat_engine.beast_standalone_strikes;
    let bs_quick = bs_cfg.get("quick").and_then(DataVal::as_map);
    let bs_heavy = bs_cfg.get("heavy").and_then(DataVal::as_map);
    let base_arts = typ_val
        .and_then(|v| v.get("arts"))
        .and_then(Value::as_array);
    let bs_f = |m: Option<&OrdMap<String, DataVal>>, k: &str, d: f64| {
        m.and_then(|x| x.get(k))
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let q_id = bs_quick
        .and_then(|m| m.get("id"))
        .and_then(DataVal::as_str)
        .unwrap_or("beast_quick");
    let h_id = bs_heavy
        .and_then(|m| m.get("id"))
        .and_then(DataVal::as_str)
        .unwrap_or("beast_heavy");
    let c_quick = base_arts
        .and_then(|a| a.first())
        .and_then(|a| a.get("c_art"))
        .and_then(Value::as_f64)
        .unwrap_or_else(|| bs_f(bs_quick, "c_art", 1.773));
    let c_heavy = base_arts
        .and_then(|a| a.get(1))
        .and_then(|a| a.get("c_art"))
        .and_then(Value::as_f64)
        .unwrap_or_else(|| bs_f(bs_heavy, "c_art", 2.655));
    let comp_id = format!(
        "beast:{}",
        if person.id.is_empty() {
            "wild"
        } else {
            person.id.as_str()
        }
    );
    let mut art_tags = vec![comp_id.clone(), "creature".to_owned()];
    if !fid.is_empty() {
        art_tags.push(fid);
    }
    let inj_mult = if person.injured_seasons.unwrap_or(0) > 0 {
        cfg_f(b_cfg, "injured_power_mult", 0.70)
    } else {
        1.0
    };
    let inline_effects = compile_beast_hooks(b_cfg, fdef, eng_el, primary_vi, &comp_id, inj_mult);
    if !btags.iter().any(|t| t == "creature") {
        btags.push("creature".to_owned());
    }
    // Emit `"life"` on standalone beasts for age/status effects (`RC505-P2-14`).
    let life = json!({
        "dao_tam": person.thien_phu.as_ref().map_or(50.0, |t| t.dao_tam),
        "dan_doc": person.dan_doc,
        "age_years": person.age,
    });
    let mut out = json!({
        "name": if person.name.is_empty() { person.id.as_str() } else { person.name.as_str() },
        "realm": realm_idx,
        "layers": layers,
        "n_body": n_body,
        "n_qi": n_qi,
        "stage_mult": stage_m,
        "ward": { "ws_base": ws },
        "purity": Value::Object(purity),
        "life": life,
        "tags": btags,
        "arts": [
            {
                "id": q_id,
                "c_art": c_quick,
                "cost_share": bs_f(bs_quick, "cost_share", 0.03),
                "cooldown": bs_f(bs_quick, "cooldown", 2.0),
                "element": art_el,
                "kind": art_kind,
                "tags": art_tags,
            },
            {
                "id": h_id,
                "c_art": c_heavy,
                "cost_share": bs_f(bs_heavy, "cost_share", 0.05),
                "cooldown": bs_f(bs_heavy, "cooldown", 4.0),
                "element": art_el,
                "kind": art_kind,
                "tags": art_tags,
            },
        ],
    });
    if !inline_effects.is_empty() {
        out["effects"] = Value::Array(inline_effects);
    }
    out
}
