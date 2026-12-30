//! Phù Bảo combat spec compiler and shared talisman helper utilities split from
//! `fight_compile_talismans.rs` (`<= 780` LOC, `RC505-P1-28`).

use serde_json::{Value, json};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::dao::way::{DaoWayCatalog, WayCharState};

use super::fight_companions::SCOPE_TO_ENGINE;
use super::fight_compile_extra::is_combat_element;
use super::fight_compile_gear::parse_guard_mode_conds;
use super::fight_compile_slots::{ArtPushCtx, FreeSlotTracker, push_lib_art_with_free};
use crate::views::{extract_root_state, item_template_id};

pub(super) fn tal_f(map: Option<&OrdMap<String, DataVal>>, key: &str, default: f64) -> f64 {
    map.and_then(|m| m.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

pub(super) fn tal_f_vec(
    map: Option<&OrdMap<String, DataVal>>,
    key: &str,
    default: &[f64],
) -> Vec<f64> {
    map.and_then(|m| m.get(key))
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_f64).collect())
        .filter(|v: &Vec<f64>| !v.is_empty())
        .unwrap_or_else(|| default.to_vec())
}

pub(super) fn parse_default_guard_text(guard_text: &str) -> Vec<Value> {
    let raw = guard_text.trim();
    let s = raw.to_ascii_lowercase();
    if s.is_empty() || s == "none" || s == "always" || s == "auto" {
        return Vec::new();
    }
    if let Some(conds) = parse_guard_mode_conds(raw) {
        return conds;
    }
    let op = ["<=", ">=", "==", "<", ">"]
        .into_iter()
        .find(|&op| s.contains(op))
        .unwrap_or_else(|| if s.contains("cleansable") { ">=" } else { "<=" });
    let side = if s.contains("foe") { "foe" } else { "own" };
    if s.contains("cleansable") {
        return vec![json!({"read": format!("{side}.cleansable"), "op": op, "value": 1.0})];
    }
    let extract_num = |fallback: f64| -> f64 {
        let mut buf = String::new();
        for ch in s.chars() {
            if ch.is_ascii_digit() || (ch == '.' && !buf.is_empty() && !buf.contains('.')) {
                buf.push(ch);
            } else if !buf.is_empty() {
                break;
            }
        }
        buf.parse::<f64>().unwrap_or(fallback)
    };
    let extract_pct = |fallback: f64| -> f64 {
        let v = extract_num(fallback);
        if v > 1.0 { v / 100.0 } else { v }
    };
    if s.contains("spiritual") || s.contains("qi") || s.contains("linh") {
        return vec![
            json!({"read": format!("{side}.qi_share"), "op": op, "value": extract_pct(0.50)}),
        ];
    }
    if s.contains("health") || s.contains("hp") {
        return vec![
            json!({"read": format!("{side}.hp_share"), "op": op, "value": extract_pct(0.50)}),
        ];
    }
    if s.contains("time") {
        return vec![json!({"read": "time", "op": op, "value": extract_num(10.0)})];
    }
    Vec::new()
}

/// Port of v1 `Talismans.compile_phu_bao_spec` (`talismans.gd:3075-3175`, `RC505-P1-28`,
/// `RC14-5C-12`, `RC14-5C-46`).
pub(super) fn collect_phu_bao_json(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
    gd: &GameData,
    sheet: &StatSheet,
    is_blind: bool,
) -> Option<Value> {
    let pb_slot = person.slotted_phu_bao.as_ref()?.as_object()?;
    let item_id = pb_slot
        .get("item_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())?;
    let pb_item = owned_items.iter().find(|it| it.id == item_id)?;
    let charges_left = pb_item.charges.unwrap_or(0.0).floor() as i64;
    if pb_item.is_phu_bao != Some(true) || charges_left <= 0 {
        return None;
    }
    if !crate::views::is_item_not_lost_or_destroyed(pb_item)
        || pb_item.reserved.unwrap_or(false)
        || pb_item.consigned.unwrap_or(false)
    {
        return None;
    }
    let t_cfg = &gd.crafting_talismans.config;
    let pb_cfg = t_cfg.get("phu_bao").and_then(DataVal::as_map);
    let max_r = gd.realms.len().saturating_sub(1).max(2) as i64;
    let pb_tier = pb_item.tier.or(pb_item.grade).unwrap_or(2).clamp(2, max_r);
    let sealed_art_id = pb_item
        .sealed_art_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            pb_item
                .extras
                .get("sealed_art_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("");
    let sealed_art = (!sealed_art_id.is_empty())
        .then(|| gd.combat_arts.get_by_key(sealed_art_id))
        .flatten();
    let donor_c_art = pb_item
        .extras
        .get("donor_c_art")
        .and_then(Value::as_f64)
        .unwrap_or(3.0);
    let c_art_val = sealed_art
        .and_then(|a| a.fields.get("c_art").and_then(DataVal::as_f64))
        .unwrap_or(donor_c_art);
    let c_pb = (tal_f(pb_cfg, "c_pb_base", 2.8) + tal_f(pb_cfg, "c_pb_slope", 0.25) * c_art_val)
        .clamp(
            tal_f(pb_cfg, "c_pb_min", 3.0),
            tal_f(pb_cfg, "c_pb_max", 4.5),
        );
    let base_m_arr = tal_f_vec(pb_cfg, "base_M", &[45.0, 62.0, 80.0]);
    let m_idx = ((pb_tier - 2) as usize).min(base_m_arr.len().saturating_sub(1));
    let default_l4 = tal_f(pb_cfg, "default_loot_l4_pts", 15.0);
    let l4_pts = pb_item
        .sealed_l4_pts
        .as_ref()
        .and_then(Value::as_f64)
        .or_else(|| pb_item.extras.get("sealed_l4_pts").and_then(Value::as_f64))
        .unwrap_or(default_l4);
    let m_pb = base_m_arr[m_idx] * (1.0 + l4_pts / 100.0);
    let raw_el = pb_item
        .sealed_element
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            pb_item
                .extras
                .get("sealed_element")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
        .or_else(|| pb_item.element.as_deref().filter(|s| !s.is_empty()))
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let mapped_el = SCOPE_TO_ENGINE
        .iter()
        .find(|(vi, _)| *vi == raw_el.as_str())
        .map_or(raw_el.as_str(), |(_, eng)| *eng);
    // Keep elementless Phù Bảo untyped (`""`) instead of defaulting to `"metal"` (`RC14-5C-46`).
    let el = if is_combat_element(mapped_el) {
        mapped_el
    } else {
        ""
    };
    let dtype = if el.is_empty() || el == "metal" || el == "earth" {
        "phys"
    } else if let Some(et) = gd.combat_engine.elem_type.get(el) {
        et.as_str()
    } else if sealed_art.is_some_and(|a| a.kind == "elem") {
        "elem"
    } else {
        "phys"
    };
    let mut tags = vec!["talisman".to_owned(), "hit".to_owned()];
    for tg in [raw_el.as_str(), el, dtype] {
        if !tg.is_empty() && !tags.iter().any(|x| x == tg) {
            tags.push(tg.to_owned());
        }
    }
    let gap = (pb_tier - person.realm_index).max(0) as f64;
    let tp = sheet.total("talisman_power_pct");
    let mut windup_ms = 0_i64;
    let mut qi_share = 0.0_f64;
    if gap >= 1.0 {
        let w_s = (tal_f(pb_cfg, "windup_base", 0.5) + tal_f(pb_cfg, "windup_per_gap", 0.75) * gap)
            / (1.0 + tp.max(0.0) / 100.0);
        windup_ms = (w_s.max(tal_f(pb_cfg, "windup_min", 0.5)) * 1000.0).round() as i64;
        let skill_key = t_cfg
            .get("skill")
            .and_then(DataVal::as_str)
            .unwrap_or("phu_luc");
        let l_phu = person
            .skills
            .as_ref()
            .and_then(|s| s.get(skill_key))
            .map_or(0.0, |e| e.level.max(0) as f64);
        let denom = 1.0 + (l_phu * tal_f(pb_cfg, "qi_mit_per_level", 10.0) + tp.max(0.0)) / 100.0;
        qi_share =
            ((tal_f(pb_cfg, "qi_per_gap", 0.12) * gap) / denom).min(tal_f(pb_cfg, "qi_cap", 0.35));
    }
    let safety_latch = person
        .extras
        .get("phu_bao_safety_latch")
        .and_then(Value::as_bool)
        .unwrap_or(true);
    let blind_auto_arm = pb_slot
        .get("blind_auto_arm")
        .and_then(Value::as_bool)
        .or(pb_item.blind_auto_arm)
        .or_else(|| {
            pb_item
                .extras
                .get("blind_auto_arm")
                .and_then(Value::as_bool)
        })
        .or_else(|| {
            person
                .extras
                .get("phu_bao_blind_auto_arm")
                .and_then(Value::as_bool)
        })
        .unwrap_or(true);
    let explicit_armed = person
        .extras
        .get("phu_bao_armed")
        .or_else(|| pb_slot.get("armed"))
        .and_then(Value::as_bool);
    let armed = if is_blind {
        blind_auto_arm
    } else {
        explicit_armed.unwrap_or(!safety_latch)
    };
    let unarmed_reason = if is_blind {
        "Blind Auto-Arm OFF"
    } else {
        "Safety Latch SAFE"
    };
    let ready_cd = tal_f(pb_cfg, "ready_cd", 2.5);
    let uses_per_fight = charges_left.min(tal_f(pb_cfg, "uses_per_fight", 1.0).max(1.0) as i64);
    let mut guards = Vec::new();
    if let Some(gs) = pb_slot.get("guard_spec").and_then(Value::as_array) {
        for gv in gs {
            if let Some(mode) = gv.as_str() {
                if let Some(conds) = parse_guard_mode_conds(mode) {
                    guards.extend(conds);
                } else {
                    guards.extend(parse_default_guard_text(mode));
                }
            } else if gv.is_object() {
                guards.push(gv.clone());
            }
        }
    } else {
        let def_g = pb_item
            .default_guard
            .as_ref()
            .and_then(Value::as_str)
            .unwrap_or("own_health_pct <= 50");
        guards.extend(parse_default_guard_text(def_g));
    }
    let mut out = json!({
        "id": pb_item.id,
        "tier": pb_tier,
        "c_pb": c_pb,
        "M_pb": m_pb,
        "dtype": dtype,
        "element": el,
        "parts": [[1.0, dtype, el]],
        "tags": tags,
        "armed": armed,
        "unarmed_reason": unarmed_reason,
        "ready_cd": ready_cd,
        "ready_cd_ms": (ready_cd * 1000.0).round() as i64,
        "windup_ms": windup_ms,
        "qi_share": qi_share,
        "blood_ratio": tal_f(pb_cfg, "pb_blood_ratio", 0.50),
        "uses_per_fight": uses_per_fight,
    });
    if !guards.is_empty() {
        out["guards"] = Value::Array(guards);
    }
    Some(out)
}

pub(super) type PrepOff = Option<(String, usize, Vec<String>)>;
pub(super) type PrepDef = Option<(String, usize)>;

pub(super) struct PrepApplyCtx<'a> {
    pub off_prep: PrepOff,
    pub def_prep: PrepDef,
    pub prep_pts_arr: &'a [f64],
    pub floor_mult: f64,
    pub tp: f64,
}

pub(super) fn apply_fight_prep_effects(
    ctx: PrepApplyCtx<'_>,
    ward_obj: &mut Value,
    body_opt: &mut Option<Value>,
    inline_effects: &mut Vec<Value>,
) -> i64 {
    let PrepApplyCtx {
        off_prep,
        def_prep,
        prep_pts_arr,
        floor_mult,
        tp,
    } = ctx;
    let mut huyen_tier: i64 = -1;
    if let Some((dtpl, dtier)) = def_prep {
        let pbase_d = prep_pts_arr[dtier.min(prep_pts_arr.len().saturating_sub(1))];
        let peff_d = pbase_d * floor_mult.max(1.0 + tp / 100.0);
        if dtpl == "huyen_thuan_phu" {
            huyen_tier = dtier as i64;
            if let Some(wmap) = ward_obj.as_object_mut() {
                wmap.insert("shield_prep_pts".to_owned(), json!(peff_d));
            }
        } else if dtpl == "thiet_cot_phu" {
            let bobj = body_opt.get_or_insert_with(|| json!({ "layers": [0.0, 0.0, 0.0, 0.0] }));
            if let Some(bmap) = bobj.as_object_mut() {
                let mut bl = bmap
                    .get("layers")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_else(|| vec![json!(0.0); 4]);
                while bl.len() < 4 {
                    bl.push(json!(0.0));
                }
                bl[2] = json!(bl[2].as_f64().unwrap_or(0.0) + peff_d);
                bmap.insert("layers".to_owned(), Value::Array(bl));
            }
        }
    }
    if let Some((otpl, otier, oscope)) = off_prep {
        let pbase_o = prep_pts_arr[otier.min(prep_pts_arr.len().saturating_sub(1))];
        let peff_o = pbase_o * floor_mult.max(1.0 + tp / 100.0);
        let mut mod_non_tal = json!({ "L4": peff_o, "not_tags": ["talisman"] });
        let mut mod_tal = json!({ "L4": pbase_o, "tags": ["talisman"] });
        let mut emit_tal_mod = true;
        if let Some(sc0) = oscope.first().map(|s| s.to_ascii_lowercase()) {
            let eng_sc = SCOPE_TO_ENGINE
                .iter()
                .find(|(vi, _)| *vi == sc0.as_str())
                .map_or(sc0.as_str(), |(_, eng)| *eng);
            if is_combat_element(eng_sc) {
                mod_non_tal["element"] = json!(eng_sc);
                mod_tal["element"] = json!(eng_sc);
            } else {
                mod_non_tal["tags"] = json!([sc0]);
                emit_tal_mod = false;
            }
        }
        let mut do_list = vec![json!({ "mod": mod_non_tal })];
        if emit_tal_mod {
            do_list.push(json!({ "mod": mod_tal }));
        }
        inline_effects.push(json!({
            "id": format!("prep:{otpl}"),
            "on": "always",
            "do": do_list,
        }));
    }
    huyen_tier
}

pub(super) struct GuardLookup<'a> {
    pub obj: &'a serde_json::Map<String, Value>,
    pub guards_map: Option<&'a serde_json::Map<String, Value>>,
    pub person: &'a PersonRecord,
    pub it: &'a ItemRecord,
    pub tdef: &'a sim_data::TalismanDef,
    pub iid: &'a str,
    pub slot_str: Option<&'a str>,
    pub idx: usize,
}

pub(super) fn resolve_slot_guards(g: &GuardLookup<'_>) -> (Vec<Value>, bool) {
    let mut guards = Vec::new();
    let mut has_user = false;
    if let Some(gs) = g.obj.get("guard_spec").and_then(Value::as_array) {
        for gv in gs {
            if gv.is_object() {
                guards.push(gv.clone());
                has_user = true;
            } else if let Some(m) = gv.as_str()
                && let Some(conds) = parse_guard_mode_conds(m)
            {
                guards.extend(conds);
                has_user = true;
            }
        }
    }
    if !guards.is_empty() {
        return (guards, has_user);
    }
    let guard_mode = g
        .guards_map
        .and_then(|m| {
            m.get(g.iid)
                .or_else(|| g.slot_str.and_then(|s| m.get(s)))
                .or_else(|| m.get(&g.idx.to_string()))
        })
        .and_then(Value::as_str)
        .or_else(|| {
            g.slot_str
                .and_then(|s| g.person.extras.get(&format!("talisman_guard:{s}")))
                .or_else(|| g.person.extras.get(&format!("talisman_guard:{}", g.idx)))
                .and_then(Value::as_str)
        });
    if let Some(mode) = guard_mode
        && let Some(conds) = parse_guard_mode_conds(mode)
    {
        return (conds, true);
    }
    let def_g =
        g.it.default_guard
            .as_ref()
            .and_then(Value::as_str)
            .or_else(|| {
                g.tdef
                    .fields
                    .get("art_spec")
                    .and_then(|a| a.get("default_guard"))
                    .and_then(DataVal::as_str)
            })
            .unwrap_or("");
    (parse_default_guard_text(def_g), false)
}

/// Port of v1 `FighterCompiler::_apply_npc_pill_belt` (`fighter_compiler.gd:718-769`, `RC14-5C-06`).
/// Applied in ranking mode too (`RC15-5C-14`), while skipping persisted `fight_prep["pill"]` when
/// `for_ranking == true` (`RC16-5C-13`); callers skip it for blind fights, pure arenas, and tribulations.
pub(super) fn apply_npc_pill_belt(
    person: &PersonRecord,
    held_effects: &[String],
    tech_effects: &[Value],
    realm_idx: usize,
    for_ranking: bool,
    out: &mut Value,
) {
    if !for_ranking {
        let prep_pill = person
            .extras
            .get("fight_prep")
            .and_then(|fp| fp.get("pill"))
            .or_else(|| person.extras.get("pill"))
            .filter(|v| v.as_object().is_some_and(|m| !m.is_empty()));
        if let Some(pp) = prep_pill {
            out["pill"] = pp.clone();
            return;
        }
    }
    if out.get("pill").is_some() || person.is_player {
        return;
    }
    let mut has_pill_smoke = false;
    let mut has_pill_trigger = false;
    if let Some(arts_arr) = out.get("arts").and_then(Value::as_array) {
        for raw_a in arts_arr {
            let Some(ad) = raw_a.as_object() else {
                continue;
            };
            let aid = ad
                .get("lib")
                .or_else(|| ad.get("id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            if aid == "pill-smoke" {
                has_pill_smoke = true;
                has_pill_trigger = true;
                break;
            }
            // RC15-5C-27: only the build entry's own tags trigger the belt (`fighter_compiler.gd:740`).
            let inline_pill_tag = ad
                .get("tags")
                .and_then(Value::as_array)
                .is_some_and(|tags| tags.iter().any(|t| t.as_str() == Some("pill")));
            if inline_pill_tag {
                has_pill_trigger = true;
            }
        }
    }
    let is_alchemist_heart =
        |raw: &str| sim_rules::dao::base_effect_name(raw) == "Alchemist's Heart";
    let has_alchemist_heart = held_effects.iter().any(|ef| is_alchemist_heart(ef))
        || tech_effects
            .iter()
            .any(|ef| ef.as_str().is_some_and(is_alchemist_heart));
    let dan_dao_lv = person
        .skills
        .as_ref()
        .and_then(|s| s.get("dan_dao"))
        .map_or(0, |e| e.level);
    if !has_pill_smoke && !has_alchemist_heart && !(dan_dao_lv >= 5 && has_pill_trigger) {
        return;
    }
    let mut pill_el = String::new();
    let mut best_p = -1.0_f64;
    if let Some(pur) = out.get("purity").and_then(Value::as_object) {
        let mut pkeys: Vec<&String> = pur.keys().collect();
        pkeys.sort();
        for pk in pkeys {
            let pv = pur.get(pk).and_then(Value::as_f64).unwrap_or(0.0);
            if pv > best_p {
                best_p = pv;
                pill_el = pk.clone();
            }
        }
    }
    out["pill"] = json!({
        "element": pill_el,
        "grade": ((realm_idx as i64) + 1).clamp(1, 5),
        "count": 2,
        "fail": 0.0,
    });
}

/// Port of v1 `FighterCompiler::has_slotted_shield_ward` (`fighter_compiler.gd:1964-2025`, `RC14-5C-40`).
pub(super) fn has_slotted_shield_ward(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
    used_ids: &[String],
    gd: &GameData,
) -> bool {
    if person
        .extras
        .get("fight_prep")
        .and_then(|fp| fp.get("has_slotted_shield_ward"))
        .or_else(|| person.extras.get("has_slotted_shield_ward"))
        .and_then(Value::as_bool)
        == Some(true)
    {
        return true;
    }
    let tal_has_shield = |tpl: &str| -> bool {
        gd.crafting_talismans
            .talismans
            .get_by_key(tpl)
            .and_then(|d| d.fields.get("art_spec"))
            .and_then(|a| a.get("s_tal"))
            .and_then(DataVal::as_f64)
            .is_some_and(|v| v > 0.0)
    };
    let is_live_tal = |x: &ItemRecord| -> bool {
        x.kind.as_deref().is_none_or(|k| k == "talisman")
            && x.is_phu_bao != Some(true)
            && !x.reserved.unwrap_or(false)
            && !x.consigned.unwrap_or(false)
            && crate::views::is_item_not_lost_or_destroyed(x)
            && x.qty.unwrap_or(0.0) > 0.0
    };
    if let Some(arr) = person.slotted_talismans.as_ref().and_then(Value::as_array) {
        for raw_st in arr {
            let Some(obj) = raw_st.as_object() else {
                continue;
            };
            // RC16-5C-28: whenever `item_id` is present, ALWAYS verify live owned stock BEFORE
            // trusting cached `template_id` so depleted/sold/reserved shield talismans never pass.
            let iid = obj
                .get("item_id")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty());
            let tpl = if let Some(item_id) = iid {
                let Some(live_it) = owned_items
                    .iter()
                    .find(|x| x.id == item_id && is_live_tal(x))
                else {
                    continue;
                };
                item_template_id(live_it)
                    .or_else(|| {
                        obj.get("template_id")
                            .or_else(|| obj.get("template"))
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                    })
                    .unwrap_or("")
            } else {
                let raw_tpl = obj
                    .get("template_id")
                    .or_else(|| obj.get("template"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or("");
                if raw_tpl.is_empty() {
                    continue;
                }
                if person.is_player
                    && !owned_items
                        .iter()
                        .any(|x| is_live_tal(x) && item_template_id(x) == Some(raw_tpl))
                {
                    continue;
                }
                raw_tpl
            };
            if !tpl.is_empty() && tal_has_shield(tpl) {
                return true;
            }
        }
    }
    if !person.is_player
        && let Some(pouch) = person.talisman_pouch.as_ref().and_then(Value::as_array)
    {
        for raw_p in pouch {
            let pid_item = raw_p
                .get("item_id")
                .or_else(|| raw_p.get("id"))
                .and_then(Value::as_str)
                .or_else(|| raw_p.as_str())
                .unwrap_or("");
            if let Some(pit) = owned_items
                .iter()
                .find(|x| x.id == pid_item && is_live_tal(x))
                && let Some(ptpl) = item_template_id(pit)
                && tal_has_shield(ptpl)
            {
                return true;
            }
        }
    }
    for iid in used_ids {
        let Some(rec) = owned_items.iter().find(|x| &x.id == iid) else {
            continue;
        };
        if let Some(named) = rec.named.as_deref().filter(|s| !s.is_empty())
            && let Some(cit) = gd.combat_items.get_by_key(named)
            && cit.wards.iter().any(|w| {
                w.fields
                    .get("shield")
                    .and_then(DataVal::as_f64)
                    .is_some_and(|v| v > 0.0)
            })
        {
            return true;
        }
        if let Some(base_id) = rec.base.as_deref().filter(|s| !s.is_empty())
            && let Some(bd) = gd.combat_bases.get_by_key(base_id)
            && bd
                .common_ward_obj
                .as_ref()
                .and_then(|cw| cw.get("fields"))
                .and_then(|f| f.get("shield"))
                .and_then(DataVal::as_f64)
                .is_some_and(|v| v > 0.0)
        {
            return true;
        }
    }
    false
}

/// Appends open Dao Way arts in deterministic sorted order (`fight_compile.rs` split).
pub(super) fn append_way_arts(
    way_catalog: Option<&DaoWayCatalog>,
    way_state: &WayCharState,
    gd: &GameData,
    art_cap: usize,
    art_seen: &mut Vec<String>,
    arts: &mut Vec<Value>,
    free_tracker: &mut FreeSlotTracker,
) {
    let Some(wc) = way_catalog else {
        return;
    };
    let mut wids: Vec<&String> = way_state.way_nodes_open.keys().collect();
    wids.sort();
    for wid in wids {
        let Some(wg) = wc.way(wid) else { continue };
        let mut open = way_state
            .way_nodes_open
            .get(wid)
            .cloned()
            .unwrap_or_default();
        open.sort();
        for nid in open {
            if let Some(aid) = wg.nodes.get(nid as usize).and_then(|n| n.art_id.as_deref()) {
                push_lib_art_with_free(
                    &mut ArtPushCtx {
                        gd,
                        cap: art_cap,
                        seen: art_seen,
                        arts,
                        free_tracker: Some(free_tracker),
                    },
                    aid,
                    false,
                    false,
                    None,
                );
            }
        }
    }
}

/// Sums own unscoped `damage_more` from modifiers + worn named items so typical L2 never double-counts.
#[must_use]
pub(super) fn compute_own_l2(modifiers: &[Value], named_items: &[Value], gd: &GameData) -> f64 {
    let mut own_l2 = 0.0_f64;
    for mv in modifiers {
        let is_unscoped = mv
            .get("scope")
            .and_then(Value::as_array)
            .is_none_or(Vec::is_empty);
        if is_unscoped && mv.get("key").and_then(Value::as_str) == Some("damage_more") {
            own_l2 += mv.get("value").and_then(Value::as_f64).unwrap_or(0.0);
        }
    }
    for n_id in named_items {
        if let Some(nid) = n_id.as_str()
            && let Some(cit) = gd.combat_items.get_by_key(nid)
        {
            for cm in &cit.modifiers {
                if cm.key == "damage_more" && cm.scope.is_empty() {
                    own_l2 += cm.value;
                }
            }
        }
    }
    own_l2
}

/// Builds engine-keyed element/variant/road purity map from `person.linh_can`.
#[must_use]
pub(super) fn build_purity_map(person: &PersonRecord) -> serde_json::Map<String, Value> {
    let mut purity = serde_json::Map::new();
    let root = extract_root_state(person);
    for (el, val) in root
        .elements
        .iter()
        .chain(root.variants.iter())
        .chain(root.road.iter())
    {
        if let Some((_, eng)) = SCOPE_TO_ENGINE.iter().find(|(vi, _)| *vi == el.as_str())
            && *val > 0.0
        {
            purity.insert((*eng).to_owned(), json!(root.purity(el)));
        }
    }
    purity
}
