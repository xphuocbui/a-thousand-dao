//! Slotted combat talismans, `fight_prep`, NPC `talisman_pouch`, and Phù Bảo compilation
//! split from `fight_compile_loadout.rs` (`<= 780` LOC, `RC505-P0-23`, `RC505-P1-28`).

use serde_json::{Value, json};
use sim_core::gmath;
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::stat_sheet::StatSheet;

use super::fight_companions::SCOPE_TO_ENGINE;
use super::fight_compile_extra::{
    is_usable_talisman, resolve_combat_talisman_tier, resolve_diagram_id, sum_talisman_stack_qty,
};
pub(super) use super::fight_compile_phu_bao::{
    GuardLookup, PrepApplyCtx, PrepDef, PrepOff, apply_fight_prep_effects, collect_phu_bao_json,
    has_slotted_shield_ward, parse_default_guard_text, resolve_slot_guards, tal_f, tal_f_vec,
};
use crate::views::item_template_id;

/// Bundled context for [`append_slotted_talismans`] (keeps argument count `<= 7`, zero `#[allow]`).
pub(super) struct TalismanCompileCtx<'a> {
    pub person: &'a PersonRecord,
    pub owned_items: &'a [ItemRecord],
    pub used_ids: &'a [String],
    pub gd: &'a GameData,
    pub sheet: &'a StatSheet,
    pub held_effects: &'a [String],
    pub w_layers: &'a [f64],
    pub ws_base: f64,
    pub stage_m: f64,
    pub art_cap: usize,
    pub free_talisman_slots: usize,
    pub is_blind: bool,
    pub situation: &'a str,
    pub ward_obj: &'a mut Value,
    pub body_opt: &'a mut Option<Value>,
    pub arts: &'a mut Vec<Value>,
    pub art_seen: &'a mut Vec<String>,
    pub inline_effects: &'a mut Vec<Value>,
}

pub(super) fn count_ordinary_arts(arts: &[Value]) -> usize {
    arts.iter()
        .filter(|a| {
            let is_tal_free = a
                .get("talisman_free_slot")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let free_k = a
                .get("free_slot_kind")
                .and_then(Value::as_str)
                .unwrap_or("");
            !is_tal_free && free_k.is_empty()
        })
        .count()
}

/// Port of v1 `fighter_compiler.gd:2045-2315` compiling slotted combat talismans straight from
/// `crafting_talismans.json["talismans"][].art_spec`, wiring `talisman_power_pct`, `fight_prep`,
/// and NPC `talisman_pouch` (`RC505-P0-23`).
pub(super) fn append_slotted_talismans(ctx: TalismanCompileCtx<'_>) {
    let TalismanCompileCtx {
        person,
        owned_items,
        used_ids,
        gd,
        sheet,
        held_effects,
        w_layers,
        ws_base,
        stage_m,
        art_cap,
        free_talisman_slots,
        is_blind,
        situation,
        ward_obj,
        body_opt,
        arts,
        art_seen,
        inline_effects,
    } = ctx;
    let t_cfg = &gd.crafting_talismans.config;
    let prep_pts_arr = tal_f_vec(
        Some(t_cfg),
        "prep_base_pts",
        &[12.0, 16.0, 20.0, 25.0, 30.0],
    );
    let floor_pct = tal_f(Some(t_cfg), "talisman_power_floor_pct", -50.0);
    let floor_mult = 1.0 + floor_pct / 100.0;
    let tp = sheet.total("talisman_power_pct");
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let base_stock = tal_f(Some(t_cfg), "base_stock", 3.0).max(1.0) as i64;
    let stock_cap = (base_stock + gmath::floori(sheet.total("talisman_stock")).max(0)).max(1);
    let free_uses_tal = if held_effects
        .iter()
        .any(|ef| sim_rules::dao::base_effect_name(ef) == "Thousand Talismans")
    {
        2
    } else {
        0
    };
    let extra_stock_cap = i64::from(
        held_effects
            .iter()
            .any(|ef| sim_rules::dao::base_effect_name(ef) == "World in a Sleeve"),
    );
    // RC15-5C-07: the shield-ward gate applies to players too (`fighter_compiler.gd:2104`).
    let has_shield_ward = has_slotted_shield_ward(person, owned_items, used_ids, gd);
    let (mut off_prep, mut def_prep) = read_fight_prep(
        person,
        owned_items,
        gd,
        max_r,
        (is_blind, has_shield_ward),
        situation,
    );
    let pouch_ctx = PouchScanCtx {
        person,
        owned_items,
        gd,
        max_r,
        is_blind,
        stock_cap: stock_cap + extra_stock_cap,
        free_uses: free_uses_tal,
        has_slotted_shield_ward: has_shield_ward,
    };
    let npc_pouch_slots = collect_npc_pouch(&pouch_ctx, &mut off_prep, &mut def_prep);
    let huyen_tier = apply_fight_prep_effects(
        PrepApplyCtx {
            off_prep,
            def_prep,
            prep_pts_arr: &prep_pts_arr,
            floor_mult,
            tp,
        },
        ward_obj,
        body_opt,
        inline_effects,
    );
    let u_table = if !gd.combat_engine.u.is_empty() {
        gd.combat_engine.u.as_slice()
    } else {
        &[6.31, 15.85, 39.81, 100.0, 251.19]
    };
    let w_ref = gd
        .combat_library_meta
        .constants
        .get("w_ref")
        .and_then(DataVal::as_f64)
        .filter(|&v| v > 0.0)
        .unwrap_or(2.587);
    let y2 = w_layers.first().copied().unwrap_or(40.0).clamp(0.0, 150.0);
    let y3 = w_layers.get(1).copied().unwrap_or(40.0).clamp(0.0, 150.0);
    let y4_other = w_layers.get(2).copied().unwrap_or(20.0).clamp(0.0, 150.0);
    let y5 = w_layers.get(3).copied().unwrap_or(10.0).clamp(0.0, 150.0);
    let w235_over_wref = ((1.0 + y2 / 100.0) * (1.0 + y3 / 100.0) * (1.0 + y5 / 100.0)) / w_ref;
    let prep_tal_pts = if huyen_tier >= 0 {
        prep_pts_arr
            .get(huyen_tier as usize)
            .copied()
            .unwrap_or(0.0)
    } else {
        0.0
    };
    let ws_tal_mult = (1.0 + ws_base / 100.0).max(0.1)
        * w235_over_wref
        * (1.0 + (y4_other + prep_tal_pts + tp.max(0.0)).clamp(0.0, 150.0) / 100.0)
        * if tp < 0.0 {
            floor_mult.max(1.0 + tp / 100.0)
        } else {
            1.0
        };
    let guards_map = person
        .extras
        .get("combat_talisman_guards")
        .and_then(Value::as_object);
    let mut free_tal_rem = free_talisman_slots;
    let mut ord_count = count_ordinary_arts(arts);
    let mut has_slotted_attack = false;
    let mut push_art = |tpl: &str,
                        tier: i64,
                        stock: i64,
                        is_free: bool,
                        guards: Vec<Value>,
                        has_user_guard: bool|
     -> bool {
        let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl) else {
            return false;
        };
        let aspec = tdef.fields.get("art_spec").and_then(DataVal::as_map);
        let art_id = format!("tal:{tpl}:t{tier}");
        if aspec.is_none() || art_seen.iter().any(|x| x == &art_id) {
            return false;
        }
        if !is_free && count_ordinary_arts(arts) >= art_cap {
            return false;
        }
        let raw_el = tdef.element.to_ascii_lowercase();
        let eng_el = SCOPE_TO_ENGINE
            .iter()
            .find(|(vi, _)| *vi == raw_el.as_str())
            .map_or(raw_el.as_str(), |(_, eng)| *eng)
            .to_owned();
        let mut tags: Vec<String> = aspec
            .and_then(|m| m.get("tags"))
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .filter(|&s| s != "cheap")
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        if !tags.iter().any(|t| t == "talisman") {
            tags.insert(0, "talisman".to_owned());
        }
        let c_art = tal_f(aspec, "c_art", 0.0);
        if c_art > 0.0 {
            has_slotted_attack = true;
        }
        let kind = if !eng_el.is_empty() && gd.combat_engine.elem_type.contains_key(&eng_el) {
            "elem"
        } else {
            "phys"
        };
        let mut entry = json!({
            "id": art_id,
            "c_art": c_art,
            "cost_share": 0.0,
            "cooldown": tal_f(aspec, "cooldown", 3.0),
            "element": eng_el,
            "kind": kind,
            "tags": tags,
            "is_talisman": true,
            "talisman_free_slot": is_free,
            "talisman_tier": tier,
            "talisman_stock": stock,
            "talisman_template": tpl,
        });
        let s_tal = tal_f(aspec, "s_tal", 0.0);
        if s_tal > 0.0 {
            let u_idx = (tier as usize).min(u_table.len().saturating_sub(1));
            let s_tal_0 = s_tal
                * u_table[u_idx]
                * if tier == person.realm_index {
                    stage_m
                } else {
                    1.0
                };
            entry["talisman_ward_s"] = json!(s_tal_0 * ws_tal_mult);
            entry["talisman_ward_dur"] = json!(tal_f(aspec, "duration", 4.0));
        }
        if aspec
            .and_then(|m| m.get("cleanse"))
            .and_then(DataVal::as_bool)
            .unwrap_or(false)
            || tpl == "thanh_tam"
            || aspec.and_then(|m| m.get("kind")).and_then(DataVal::as_str) == Some("cleanse")
        {
            entry["talisman_cleanse_share"] = json!(tal_f(
                Some(t_cfg),
                "cleanse_share_talisman",
                tal_f(aspec, "cleanse_share", 0.50),
            ));
            entry["talisman_cleanse_curses"] =
                json!(tal_f(aspec, "cleanse_curses", 1.0).max(0.0) as i64);
        }
        let e_art = tal_f(aspec, "e_art", 0.0);
        if e_art > 0.0 || tpl == "than_hanh" {
            entry["escape"] = json!(if e_art > 0.0 {
                e_art
            } else {
                tal_f(Some(t_cfg), "than_hanh_e_art", 0.55)
            });
        }
        if !guards.is_empty() {
            entry["guards"] = Value::Array(guards);
            if has_user_guard {
                entry["has_user_guard"] = json!(true);
            }
        }
        art_seen.push(art_id);
        arts.push(entry);
        true
    };
    if let Some(arr) = person.slotted_talismans.as_ref().and_then(Value::as_array) {
        let mut slot_entries: Vec<(usize, bool, &serde_json::Map<String, Value>)> = arr
            .iter()
            .enumerate()
            .filter_map(|(idx, slot)| {
                let obj = slot.as_object()?;
                let want_free = obj
                    .get("free_slot")
                    .and_then(Value::as_bool)
                    .unwrap_or(false);
                Some((idx, want_free, obj))
            })
            .collect();
        slot_entries.sort_by_key(|(idx, want_free, _)| (*want_free, *idx));
        for (idx, want_free, obj) in slot_entries {
            let iid = obj.get("item_id").and_then(Value::as_str).unwrap_or("");
            let tpl_hint = obj
                .get("template_id")
                .or_else(|| obj.get("template"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let tier_hint = obj.get("tier").and_then(Value::as_i64);
            let matched = if !iid.is_empty() {
                owned_items
                    .iter()
                    .find(|x| x.id == iid && is_usable_talisman(x))
            } else if !tpl_hint.is_empty() {
                owned_items.iter().find(|x| {
                    is_usable_talisman(x)
                        && item_template_id(x) == Some(tpl_hint)
                        && tier_hint.is_none_or(|th| {
                            x.tier.or(x.grade).unwrap_or(0).clamp(0, max_r) == th.clamp(0, max_r)
                        })
                })
            } else {
                None
            };
            let Some(it) = matched else {
                continue;
            };
            let tpl = if !tpl_hint.is_empty() {
                tpl_hint
            } else {
                item_template_id(it).unwrap_or("")
            };
            let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl) else {
                continue;
            };
            let t_tier_raw = it.tier.or(it.grade).unwrap_or(0).clamp(0, max_r);
            // RC16-5C-05: reject over-realm scaled talismans (never clamp); preserve `fixed_tier`.
            let Some(t_tier) =
                resolve_combat_talisman_tier(tdef, t_tier_raw, person.realm_index.max(0), max_r)
            else {
                continue;
            };
            let summed_qty = sum_talisman_stack_qty(owned_items, tpl, t_tier_raw, max_r);
            if summed_qty <= 0 {
                continue;
            }
            let stock = summed_qty.min(stock_cap + extra_stock_cap) + free_uses_tal;
            let (is_free, used_free) = if want_free {
                if free_tal_rem > 0 {
                    (true, true)
                } else if ord_count < art_cap {
                    (false, false)
                } else {
                    continue;
                }
            } else if ord_count < art_cap {
                (false, false)
            } else if free_tal_rem > 0 {
                (true, true)
            } else {
                continue;
            };
            let slot_str = obj
                .get("slot")
                .and_then(Value::as_u64)
                .map(|s| s.to_string());
            let (guards, has_user_guard) = resolve_slot_guards(&GuardLookup {
                obj,
                guards_map,
                person,
                it,
                tdef,
                iid: if iid.is_empty() { it.id.as_str() } else { iid },
                slot_str: slot_str.as_deref(),
                idx,
            });
            if push_art(tpl, t_tier, stock, is_free, guards, has_user_guard) {
                if used_free {
                    free_tal_rem = free_tal_rem.saturating_sub(1);
                } else if !is_free {
                    ord_count += 1;
                }
            }
        }
    }
    for (tpl, tier, stock, guards) in npc_pouch_slots {
        // RC15-5C-17: free talisman slots open only once the ordinary art slots are full.
        let (is_free, used_free) = if ord_count < art_cap {
            (false, false)
        } else if free_tal_rem > 0 {
            (true, true)
        } else {
            continue;
        };
        if push_art(&tpl, tier, stock, is_free, guards, false) {
            if used_free {
                free_tal_rem = free_tal_rem.saturating_sub(1);
            } else if !is_free {
                ord_count += 1;
            }
        }
    }
    if has_slotted_attack && tp.abs() > 1e-9 {
        if tp > 0.0 {
            inline_effects.push(json!({
                "id": "talisman:power_l4",
                "on": "always",
                "do": [{ "mod": { "L4": tp, "tags": ["talisman"] } }],
            }));
        } else {
            inline_effects.push(json!({
                "id": "talisman:power_l1",
                "on": "always",
                "do": [{ "mod": { "L1": floor_pct.max(tp), "tags": ["talisman"] } }],
            }));
        }
    }
}

fn read_fight_prep(
    person: &PersonRecord,
    owned_items: &[ItemRecord],
    gd: &GameData,
    max_r: i64,
    (is_blind, has_shield_ward): (bool, bool),
    situation: &str,
) -> (PrepOff, PrepDef) {
    if is_blind {
        return (None, None);
    }
    // Oracle `Talismans.validate_fight_prep` (`talismans.gd:3050-3069`): category, `use`, realm
    // tier, shield-ward scope gate, and (players) ownership (`RC15-5C-07`).
    let valid_prep = |tpl: &str, tier: usize, want_use: &str| -> bool {
        let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl) else {
            return false;
        };
        let field = |k: &str| tdef.fields.get(k).and_then(DataVal::as_str).unwrap_or("");
        if field("category") != "fight_prep" || field("use") != want_use {
            return false;
        }
        if i64::try_from(tier).unwrap_or(i64::MAX) > person.realm_index {
            return false;
        }
        let gate = tdef
            .fields
            .get("fight_payload")
            .and_then(|fp| fp.get("scope_gate"))
            .and_then(DataVal::as_str)
            .unwrap_or("");
        if gate == "has_slotted_shield_ward" && !has_shield_ward {
            return false;
        }
        !person.is_player || sum_talisman_stack_qty(owned_items, tpl, tier as i64, max_r) > 0
    };
    let has_preset_content = |d: &&sim_data::records_entities::PersonDiagramRecord| {
        d.offense_talisman
            .as_deref()
            .is_some_and(|s| !s.trim().is_empty())
            || d.defense_talisman
                .as_deref()
                .is_some_and(|s| !s.trim().is_empty())
            || resolve_diagram_id(d).is_some()
    };
    // RC16-5C-21: select `diagram_preset_ambush` in `"ambush"` fights and `diagram_preset_foreseen`
    // in `"foreseen"` fights rather than hardcoding foreseen.
    let active_preset = if person.is_player {
        let sit_preset = if situation.eq_ignore_ascii_case("ambush") {
            person.diagram_preset_ambush.as_ref()
        } else {
            person.diagram_preset_foreseen.as_ref()
        };
        sit_preset
            .filter(has_preset_content)
            .or(person.diagram.as_ref())
    } else {
        person
            .diagram
            .as_ref()
            .or(person.diagram_preset_foreseen.as_ref())
    };
    let resolve_token = |tok: &str| -> Option<(String, usize)> {
        let tok = tok.trim();
        if tok.is_empty() {
            return None;
        }
        let it = owned_items
            .iter()
            .find(|x| x.id == tok && is_usable_talisman(x))
            .or_else(|| {
                let mut cands: Vec<&ItemRecord> = owned_items
                    .iter()
                    .filter(|x| {
                        is_usable_talisman(x)
                            && item_template_id(x) == Some(tok)
                            && x.tier.or(x.grade).unwrap_or(0) <= person.realm_index
                    })
                    .collect();
                cands.sort_by(|a, b| {
                    b.tier
                        .or(b.grade)
                        .unwrap_or(0)
                        .cmp(&a.tier.or(a.grade).unwrap_or(0))
                        .then_with(|| a.id.cmp(&b.id))
                });
                cands.into_iter().next()
            })?;
        let tpl = item_template_id(it)?;
        Some((
            tpl.to_owned(),
            it.tier.or(it.grade).unwrap_or(0).clamp(0, max_r) as usize,
        ))
    };
    let resolve_val = |v: &Value| -> Option<(String, usize)> {
        if let Some(obj) = v.as_object() {
            if let Some(iid) = obj
                .get("item_id")
                .and_then(Value::as_str)
                .filter(|s| !s.trim().is_empty())
            {
                return resolve_token(iid);
            }
            let tpl = obj
                .get("template")
                .or_else(|| obj.get("template_id"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())?;
            let tier = obj.get("tier").and_then(Value::as_i64).unwrap_or(0);
            return Some((tpl.to_owned(), tier.clamp(0, max_r) as usize));
        }
        v.as_str().and_then(resolve_token)
    };
    // Per-fight `fight_prep` override takes precedence over character preset (`RC14-5C-41`).
    let read_one = |preset_field: Option<&str>, legacy_key: &str| -> Option<(String, usize)> {
        if let Some(v) = person
            .extras
            .get("fight_prep")
            .and_then(|fp| fp.get(legacy_key))
            && let Some(res) = resolve_val(v)
        {
            return Some(res);
        }
        if let Some(raw) = preset_field.map(str::trim).filter(|s| !s.is_empty()) {
            return resolve_token(raw);
        }
        person.extras.get(legacy_key).and_then(resolve_val)
    };
    let off = read_one(
        active_preset.and_then(|d| d.offense_talisman.as_deref()),
        "offense_prep",
    )
    .and_then(|(tpl, tier)| {
        if !valid_prep(&tpl, tier, "prep_offense") {
            return None;
        }
        let tdef = gd.crafting_talismans.talismans.get_by_key(&tpl)?;
        let scope = tdef
            .fields
            .get("fight_payload")
            .and_then(|fp| fp.get("scope"))
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        Some((tpl, tier, scope))
    });
    let def = read_one(
        active_preset.and_then(|d| d.defense_talisman.as_deref()),
        "defense_prep",
    )
    .filter(|(tpl, tier)| valid_prep(tpl, *tier, "prep_defense"));
    (off, def)
}

struct PouchScanCtx<'a> {
    person: &'a PersonRecord,
    owned_items: &'a [ItemRecord],
    gd: &'a GameData,
    max_r: i64,
    is_blind: bool,
    stock_cap: i64,
    free_uses: i64,
    has_slotted_shield_ward: bool,
}

fn collect_npc_pouch(
    ctx: &PouchScanCtx<'_>,
    off_prep: &mut PrepOff,
    def_prep: &mut PrepDef,
) -> Vec<(String, i64, i64, Vec<Value>)> {
    let mut out = Vec::new();
    if ctx.person.is_player {
        return out;
    }
    let Some(pouch) = ctx.person.talisman_pouch.as_ref().and_then(Value::as_array) else {
        return out;
    };
    let mut seen_tpls: Vec<String> = ctx
        .person
        .slotted_talismans
        .as_ref()
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|s| {
                    let direct = s
                        .get("template_id")
                        .or_else(|| s.get("template"))
                        .and_then(Value::as_str)
                        .filter(|t| !t.is_empty())
                        .map(str::to_owned);
                    // RC15-5C-18: resolve `item_id`-only slot entries through `owned_items`.
                    direct.or_else(|| {
                        let iid = s.get("item_id").and_then(Value::as_str)?;
                        ctx.owned_items
                            .iter()
                            .find(|x| x.id == iid)
                            .and_then(item_template_id)
                            .map(str::to_owned)
                    })
                })
                .collect()
        })
        .unwrap_or_default();
    for raw_p in pouch {
        let pid_item = raw_p
            .get("item_id")
            .or_else(|| raw_p.get("id"))
            .and_then(Value::as_str)
            .or_else(|| raw_p.as_str())
            .unwrap_or("");
        if pid_item.is_empty() {
            continue;
        }
        let Some(pit) = ctx.owned_items.iter().find(|x| {
            x.id == pid_item
                && x.kind.as_deref() == Some("talisman")
                && x.is_phu_bao != Some(true)
                && !x.reserved.unwrap_or(false)
                && !x.consigned.unwrap_or(false)
                && crate::views::is_item_not_lost_or_destroyed(x)
                && x.qty.unwrap_or(0.0) > 0.0
        }) else {
            continue;
        };
        let ptpl = item_template_id(pit).unwrap_or("");
        let ptier_raw = pit.tier.or(pit.grade).unwrap_or(0).clamp(0, ctx.max_r);
        let Some(ptdef) = ctx.gd.crafting_talismans.talismans.get_by_key(ptpl) else {
            continue;
        };
        if ptpl == "pha_canh"
            || ptdef
                .fields
                .get("requires_pattern")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
        {
            continue;
        }
        let Some(ptier) = resolve_combat_talisman_tier(
            ptdef,
            ptier_raw,
            ctx.person.realm_index.max(0),
            ctx.max_r,
        ) else {
            continue;
        };
        let pcat = ptdef
            .fields
            .get("category")
            .and_then(DataVal::as_str)
            .unwrap_or("");
        // RC16-5C-05: nest `if !ctx.is_blind` inside `pcat == "fight_prep"` so `fight_prep`
        // talismans never fall through into `dual_use_combat` on blind fights.
        if pcat == "fight_prep" {
            if !ctx.is_blind {
                let puse = ptdef
                    .fields
                    .get("use")
                    .and_then(DataVal::as_str)
                    .unwrap_or("");
                if puse == "prep_offense" && off_prep.is_none() {
                    let scope = ptdef
                        .fields
                        .get("fight_payload")
                        .and_then(|fp| fp.get("scope"))
                        .and_then(DataVal::as_list)
                        .map(|l| {
                            l.iter()
                                .filter_map(DataVal::as_str)
                                .map(str::to_owned)
                                .collect()
                        })
                        .unwrap_or_default();
                    *off_prep = Some((ptpl.to_owned(), ptier as usize, scope));
                } else if puse == "prep_defense" && def_prep.is_none() {
                    // Gate `huyen_thuan_phu` defense prep on `has_slotted_shield_ward` (`RC14-5C-40`, `fighter_compiler.gd:2104`).
                    let scope_gate = ptdef
                        .fields
                        .get("fight_payload")
                        .and_then(|fp| fp.get("scope_gate"))
                        .and_then(DataVal::as_str)
                        .unwrap_or("");
                    if scope_gate != "has_slotted_shield_ward" || ctx.has_slotted_shield_ward {
                        *def_prep = Some((ptpl.to_owned(), ptier as usize));
                    }
                }
            }
        } else if pcat == "slotted_combat"
            || ptdef
                .fields
                .get("dual_use_combat")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
        {
            if seen_tpls.iter().any(|t| t == ptpl) {
                continue;
            }
            seen_tpls.push(ptpl.to_owned());
            let def_guard = ptdef
                .fields
                .get("art_spec")
                .and_then(|a| a.get("default_guard"))
                .and_then(DataVal::as_str)
                .unwrap_or("");
            let summed = sum_talisman_stack_qty(ctx.owned_items, ptpl, ptier, ctx.max_r).max(1);
            let stock = summed.min(ctx.stock_cap) + ctx.free_uses;
            out.push((
                ptpl.to_owned(),
                ptier,
                stock,
                parse_default_guard_text(def_guard),
            ));
        }
    }
    out
}
