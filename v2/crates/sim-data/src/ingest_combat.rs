//! Ingestion helpers for `combat_engine.json`, `combat_effects.json`, and `combat_library.json`.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::data_val::DataVal;
use crate::def_id::Interner;
use crate::defs::{
    ArtTagGrantDef, CombatArtDef, CombatBaseDef, CombatEffectDef, CombatEngineDef, CombatItemDef,
    CombatLibraryMetaDef, CombatModDef, CombatStatusDef, CombatTechEffectDef, CombatWardDef,
    EffectActionDef, EffectClosesDef, EffectCondDef, EffectCounterDef, EffectFilterDef,
    EffectLineDef, EffectRecordDef, EffectStateDef, PrepChoiceSpecDef, SheetFromDef,
};
use crate::defs_combat::EffectCountDef;
use crate::ingest_util::{
    opt_opt_f64, opt_opt_u32, opt_str_or_vec_non_empty, ordered_object_entries,
};
use crate::loader::OrderedKeyTree;
use crate::registry::GameData;
use crate::registry_ingest::{opt_f64, opt_str, opt_str_vec, opt_u32, req_object};

/// Parses `combat_effects.json` (`6,051` effects) losslessly into compact typed structs.
pub fn ingest_combat_effects(data: &mut GameData, value: &Value) -> SimResult<()> {
    let obj = req_object(value, "effects", "combat_effects")?;
    data.combat_effects = Interner::with_capacity(obj.len());
    for (k, v) in obj {
        if !v.is_object() {
            return Err(SimError::Invariant {
                reason: format!("combat_effects.effects['{k}'] must be a JSON object"),
            });
        }
        if let Some(raw_rec) = v.get("records")
            && !raw_rec.is_null()
            && !raw_rec.is_array()
        {
            return Err(SimError::Invariant {
                reason: format!("combat_effects.effects['{k}'].records must be a JSON array"),
            });
        }
        let lines = parse_effect_lines(v.get("lines"));
        let sheet_from = parse_sheet_from(v.get("sheet_from"));
        let counters = parse_effect_counters(v.get("counters"));
        let states = parse_effect_states(v.get("states"));
        let pool_more = parse_f64_map(v.get("pool_more"));
        let stack_alias = parse_str_vec_map(v.get("stack_alias"));
        let art_tag_grant = parse_art_tag_grants(v.get("art_tag_grant"));
        let free_slots = parse_u32_map(v.get("free_slots"));
        let records = parse_effect_records(v.get("records"));
        let closes = parse_effect_closes(v.get("closes"));
        let counter_count = u16::try_from(counters.len()).unwrap_or(u16::MAX);
        let record_count = u16::try_from(records.len()).unwrap_or(u16::MAX);
        let (not_run, not_run_reason) = parse_flag_or_note(v.get("not_run"));
        let (pending, pending_note) = parse_flag_or_note(v.get("pending"));
        let (approx, approx_note) = parse_flag_or_note(v.get("approx"));
        let static_mods = parse_effect_lines(v.get("static"));
        let hosts = opt_str_vec(v, "hosts");
        let host_dao_list = opt_str_or_vec_non_empty(v, "host_dao");
        data.combat_effects.try_intern_unique(
            k.clone(),
            CombatEffectDef {
                key: k.clone(),
                rule: opt_str(v, "rule"),
                source: opt_str(v, "source"),
                hosts,
                host: opt_string(v, "host"),
                host_dao_list,
                not_run,
                not_run_reason,
                pending,
                pending_note,
                lore_only: opt_bool(v, "lore_only"),
                approx,
                approx_note,
                no_ward: opt_bool(v, "no_ward"),
                body_as_l3: opt_bool(v, "body_as_L3"),
                disable_full_set: opt_bool(v, "disable_full_set"),
                diagram_always: opt_bool(v, "diagram_always"),
                carried_ground: opt_bool(v, "carried_ground"),
                static_mods,
                npc: v.get("npc").map(DataVal::from_json),
                reserve: v.get("reserve").map(DataVal::from_json),
                only_tag: opt_string(v, "only_tag"),
                engine_choice: v.get("engine_choice").map(DataVal::from_json),
                free_slots_min_cd: v.get("free_slots_min_cd").and_then(Value::as_f64),
                count: parse_effect_count(v.get("count")),
                lines,
                sheet_from,
                counters,
                states,
                pool_more,
                stack_alias,
                art_tag_grant,
                free_slots,
                unscoped_to_scope: v.get("unscoped_to_scope").map(DataVal::from_json),
                records,
                closes,
                counter_count,
                record_count,
            },
            "combat_effects.effects",
        )?;
    }
    Ok(())
}

/// Parses `combat_library.json` (`668` arts, `754` items, `32` bases, constants, defaults, typical, tech_effects).
pub fn ingest_combat_library(data: &mut GameData, value: &Value) -> SimResult<()> {
    let mut meta = CombatLibraryMetaDef::default();
    if let Some(consts) = value.get("constants").and_then(Value::as_object) {
        for (k, v) in consts {
            if k == "file_defaults" {
                meta.file_defaults = json_obj_to_dataval_map(v);
            } else if k == "build_defaults" {
                meta.build_defaults = json_obj_to_dataval_map(v);
            } else {
                meta.constants.insert(k.clone(), DataVal::from_json(v));
            }
        }
    }
    if let Some(techs) = value.get("tech_effects").and_then(Value::as_object) {
        for (k, v) in techs {
            let entries = v
                .as_array()
                .map(|arr| {
                    arr.iter()
                        .map(|e| CombatTechEffectDef {
                            name: opt_str(e, "name"),
                            unlock_layer: opt_u32(e, "unlock_layer"),
                        })
                        .collect()
                })
                .unwrap_or_default();
            meta.tech_effects.insert(k.clone(), entries);
        }
    }
    if let Some(typical) = value.get("typical").and_then(Value::as_array) {
        meta.typical = typical.iter().map(DataVal::from_json).collect();
    }
    data.combat_library_meta = meta;

    let arts = req_object(value, "arts", "combat_library")?;
    data.combat_arts = Interner::with_capacity(arts.len());
    for (k, v) in arts {
        if !v.is_object() {
            return Err(SimError::Invariant {
                reason: format!("combat_library.arts['{k}'] must be a JSON object"),
            });
        }
        data.combat_arts.try_intern_unique(
            k.clone(),
            CombatArtDef {
                id: k.clone(),
                name: opt_str(v, "name"),
                element: opt_str(v, "element"),
                kind: opt_str(v, "kind"),
                group: opt_str(v, "group"),
                cooldown: opt_f64(v, "cooldown") as f32,
                cost_share: opt_f64(v, "cost_share") as f32,
                tags: opt_str_vec(v, "tags"),
                fields: json_obj_to_dataval_map(v),
            },
            "combat_library.arts",
        )?;
    }
    let items = req_object(value, "items", "combat_library")?;
    data.combat_items = Interner::with_capacity(items.len());
    for (k, v) in items {
        if !v.is_object() {
            return Err(SimError::Invariant {
                reason: format!("combat_library.items['{k}'] must be a JSON object"),
            });
        }
        let modifiers = parse_combat_mods(v.get("modifiers"));
        let arts = json_arr_to_dataval_vec(v.get("arts"));
        let reserve_arts = json_arr_to_dataval_vec(v.get("reserve_arts"));
        let art_tags = opt_str_vec(v, "art_tags");
        let art_tags_groups = parse_art_tags_groups(v.get("art_tags"));
        let effects = json_arr_to_dataval_vec(v.get("effects"));
        let wards = parse_combat_wards(v.get("wards"));
        let modifier_count = u16::try_from(modifiers.len()).unwrap_or(u16::MAX);
        let art_count = u16::try_from(arts.len()).unwrap_or(u16::MAX);
        let ward_count = u16::try_from(wards.len()).unwrap_or(u16::MAX);
        data.combat_items.try_intern_unique(
            k.clone(),
            CombatItemDef {
                id: k.clone(),
                name: opt_str(v, "name"),
                role: opt_str(v, "role"),
                modifier_count,
                art_count,
                ward_count,
                modifiers,
                arts,
                reserve_arts,
                art_tags,
                art_tags_groups,
                effects,
                wards,
            },
            "combat_library.items",
        )?;
    }
    let bases = req_object(value, "bases", "combat_library")?;
    data.combat_bases = Interner::with_capacity(bases.len());
    for (k, v) in bases {
        if !v.is_object() {
            return Err(SimError::Invariant {
                reason: format!("combat_library.bases['{k}'] must be a JSON object"),
            });
        }
        let (common_ward, common_ward_obj) = match v.get("common_ward") {
            Some(Value::String(s)) => (Some(s.clone()), None),
            Some(obj @ Value::Object(_)) => (
                obj.get("id").and_then(Value::as_str).map(str::to_owned),
                Some(DataVal::from_json(obj)),
            ),
            _ => (None, None),
        };
        data.combat_bases.try_intern_unique(
            k.clone(),
            CombatBaseDef {
                id: k.clone(),
                roles: opt_str_vec(v, "roles"),
                common_art: opt_string(v, "common_art"),
                common_ward,
                common_ward_obj,
            },
            "combat_library.bases",
        )?;
    }
    Ok(())
}

/// Parses `combat_engine.json` (`K`, `U`, `SUPP`, `BLOCK_UNIT`, `BUFF`, `DEBUFF`, `STATUS`, `PREP_CHOICES`, etc.).
#[must_use]
pub fn parse_combat_engine(value: &Value, order: Option<&OrderedKeyTree>) -> CombatEngineDef {
    let mut status = OrdMap::new();
    if let Some(status_val) = value.get("STATUS") {
        let status_ord = order.and_then(|o| o.get("STATUS"));
        for (sid, sv, sv_ord) in ordered_object_entries(status_val, status_ord) {
            status.insert(
                sid.to_owned(),
                CombatStatusDef {
                    id: sid.to_owned(),
                    kind: opt_str(sv, "kind"),
                    dtype: opt_str(sv, "dtype"),
                    c_tick: opt_f64(sv, "c_tick"),
                    dur: opt_opt_f64(sv, "dur"),
                    cap: opt_opt_u32(sv, "cap"),
                    own_timers: opt_bool(sv, "own_timers"),
                    fields: json_obj_to_dataval_map_ordered(sv, sv_ord),
                },
            );
        }
    }
    let mut prep_choices = OrdMap::new();
    if let Some(prep_val) = value.get("PREP_CHOICES") {
        let prep_ord = order.and_then(|o| o.get("PREP_CHOICES"));
        for (pid, pv, pv_ord) in ordered_object_entries(prep_val, prep_ord) {
            prep_choices.insert(
                pid.to_owned(),
                PrepChoiceSpecDef {
                    id: pid.to_owned(),
                    way: opt_str(pv, "way"),
                    requires_effect: opt_str(pv, "requires_effect"),
                    allowed_situations: opt_str_vec(pv, "allowed_situations"),
                    mode: opt_str(pv, "mode"),
                    fields: json_obj_to_dataval_map_ordered(pv, pv_ord),
                },
            );
        }
    }
    CombatEngineDef {
        k: value
            .get("K")
            .map(|v| json_obj_to_dataval_map_ordered(v, order.and_then(|o| o.get("K"))))
            .unwrap_or_default(),
        u: opt_f64_vec(value, "U"),
        supp: opt_f64_vec(value, "SUPP"),
        block_unit: opt_f64_vec(value, "BLOCK_UNIT"),
        buff: parse_nested_f64_map(value.get("BUFF")),
        debuff: parse_nested_f64_map(value.get("DEBUFF")),
        status,
        tick_type: parse_str_map(value.get("TICK_TYPE")),
        elem_type: parse_str_map(value.get("ELEM_TYPE")),
        events: opt_str_vec(value, "EVENTS"),
        mod_keys: opt_str_vec(value, "MOD_KEYS"),
        actions: opt_str_vec(value, "ACTIONS"),
        character_mods: value
            .get("CHARACTER_MODS")
            .map(|v| {
                json_obj_to_dataval_map_ordered(v, order.and_then(|o| o.get("CHARACTER_MODS")))
            })
            .unwrap_or_default(),
        event_alias: parse_str_map(value.get("EVENT_ALIAS")),
        request_tags: opt_str_vec(value, "REQUEST_TAGS"),
        prep_choices,
        beast_standalone_strikes: value
            .get("BEAST_STANDALONE_STRIKES")
            .map(|v| {
                json_obj_to_dataval_map_ordered(
                    v,
                    order.and_then(|o| o.get("BEAST_STANDALONE_STRIKES")),
                )
            })
            .unwrap_or_default(),
    }
}

fn parse_effect_closes(value: Option<&Value>) -> Option<EffectClosesDef> {
    let obj = value.and_then(Value::as_object)?;
    let kind = obj
        .get("kind")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let stat_mods = parse_effect_lines(obj.get("stat_mods"));
    let combat_rules = obj
        .get("combat_rules")
        .map(json_obj_to_dataval_map)
        .unwrap_or_default();
    let life_rules = obj
        .get("life_rules")
        .map(json_obj_to_dataval_map)
        .unwrap_or_default();
    Some(EffectClosesDef {
        kind,
        stat_mods,
        combat_rules,
        life_rules,
    })
}

fn parse_effect_lines(value: Option<&Value>) -> Vec<EffectLineDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|l| EffectLineDef {
            key: opt_str(l, "key"),
            value: opt_f64(l, "value"),
            scope: opt_str_vec(l, "scope"),
        })
        .collect()
}

fn parse_sheet_from(value: Option<&Value>) -> Vec<SheetFromDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|s| SheetFromDef {
            key: opt_str(s, "key"),
            from: opt_str(s, "from"),
            factor: opt_f64(s, "factor"),
        })
        .collect()
}

fn parse_effect_counters(value: Option<&Value>) -> Vec<EffectCounterDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|c| EffectCounterDef {
            id: opt_str(c, "id"),
            cap: c.get("cap").and_then(Value::as_f64),
            init: c
                .get("init")
                .or_else(|| c.get("start"))
                .and_then(Value::as_f64),
            dur: c.get("dur").and_then(Value::as_f64),
            each_for: c.get("each_for").and_then(Value::as_f64),
            decay: c.get("decay").and_then(Value::as_f64),
            decay_per_pulse: c.get("decay_per_pulse").and_then(Value::as_f64),
            decay_share: c.get("decay_share").and_then(Value::as_f64),
            growing: c.get("growing").map(DataVal::from_json),
            upkeep: c.get("upkeep").map(DataVal::from_json),
        })
        .collect()
}

fn parse_effect_count(value: Option<&Value>) -> Option<EffectCountDef> {
    let v = value.filter(|x| x.is_object())?;
    Some(EffectCountDef {
        of: opt_string(v, "of"),
        cap: v.get("cap").and_then(Value::as_f64),
        exact: v.get("exact").and_then(Value::as_f64),
        role: opt_string(v, "role"),
        art_tag: opt_string(v, "art_tag"),
        minus: v
            .get("minus")
            .and_then(Value::as_i64)
            .and_then(|n| i32::try_from(n).ok())
            .unwrap_or(0),
    })
}

fn parse_effect_states(value: Option<&Value>) -> Vec<EffectStateDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|s| {
            let mods = match s.get("mods") {
                Some(Value::Array(items)) => items.iter().map(DataVal::from_json).collect(),
                Some(obj @ Value::Object(_)) => vec![DataVal::from_json(obj)],
                _ => Vec::new(),
            };
            EffectStateDef {
                id: opt_str(s, "id"),
                start: opt_bool(s, "start"),
                override_element: opt_string(s, "override_element"),
                stance_group: opt_string(s, "stance_group"),
                mods,
            }
        })
        .collect()
}

fn parse_art_tag_grants(value: Option<&Value>) -> Vec<ArtTagGrantDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|g| ArtTagGrantDef {
            if_tag: opt_str(g, "if_tag"),
            add_tags: opt_str_vec(g, "add_tags"),
            also_element: opt_string(g, "also_element"),
        })
        .collect()
}

fn parse_effect_filter(value: &Value) -> EffectFilterDef {
    EffectFilterDef {
        art_id: opt_string(value, "art_id"),
        not_art_id: opt_str_or_vec(value, "not_art_id"),
        dtype: opt_string(value, "dtype"),
        element: opt_string(value, "element"),
        group: opt_string(value, "group"),
        is_crit: value.get("is_crit").and_then(Value::as_bool),
        kind: opt_string(value, "kind"),
        source: opt_string(value, "source"),
        status: opt_str_or_vec(value, "status"),
        tags: opt_str_vec(value, "tags"),
        not_tags: opt_str_vec(value, "not_tags"),
    }
}

fn parse_effect_conds(value: Option<&Value>) -> Vec<EffectCondDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|c| EffectCondDef {
            read: opt_string(c, "read"),
            op: opt_string(c, "op"),
            value: c.get("value").map(DataVal::from_json),
            value_ref: opt_string(c, "value_ref"),
            any: parse_effect_conds(c.get("any")),
        })
        .collect()
}

fn parse_effect_records(value: Option<&Value>) -> Vec<EffectRecordDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|r| {
            let actions = r
                .get("do")
                .and_then(Value::as_array)
                .map(|list| {
                    let mut out = Vec::with_capacity(list.len());
                    for entry in list {
                        if let Some(map) = entry.as_object() {
                            for (verb, payload) in map {
                                out.push(EffectActionDef {
                                    verb: verb.clone(),
                                    payload: DataVal::from_json(payload),
                                });
                            }
                        }
                    }
                    out
                })
                .unwrap_or_default();
            EffectRecordDef {
                id: opt_str(r, "id"),
                on: opt_str(r, "on"),
                filter: r.get("filter").map(parse_effect_filter),
                conds: parse_effect_conds(r.get("if")),
                actions,
                chance: r.get("chance").map(DataVal::from_json),
                limit: r.get("limit").map(DataVal::from_json),
                scale: r.get("scale").map(DataVal::from_json),
                fixed: r.get("fixed").map(DataVal::from_json),
                held: r.get("held").map(DataVal::from_json),
            }
        })
        .collect()
}

fn parse_combat_mods(value: Option<&Value>) -> Vec<CombatModDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|m| CombatModDef {
            key: opt_str(m, "key"),
            value: opt_f64(m, "value"),
            scope: opt_str_vec(m, "scope"),
        })
        .collect()
}

fn parse_combat_wards(value: Option<&Value>) -> Vec<CombatWardDef> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .map(|w| CombatWardDef {
            id: opt_str(w, "id"),
            name: opt_str(w, "name"),
            fields: w
                .get("fields")
                .map(json_obj_to_dataval_map)
                .unwrap_or_default(),
            not_run: opt_str_vec(w, "not_run"),
        })
        .collect()
}

pub(crate) fn json_obj_to_dataval_map(value: &Value) -> OrdMap<String, DataVal> {
    json_obj_to_dataval_map_ordered(value, None)
}

pub(crate) fn json_obj_to_dataval_map_ordered(
    value: &Value,
    order: Option<&OrderedKeyTree>,
) -> OrdMap<String, DataVal> {
    let mut out = OrdMap::new();
    for (k, v, child_ord) in ordered_object_entries(value, order) {
        out.insert(
            k.to_owned(),
            DataVal::from_json_ordered_strip_docs(v, child_ord),
        );
    }
    out
}

pub(crate) fn json_arr_to_dataval_vec(value: Option<&Value>) -> Vec<DataVal> {
    value
        .and_then(Value::as_array)
        .map(|a| a.iter().map(DataVal::from_json).collect())
        .unwrap_or_default()
}

fn parse_flag_or_note(value: Option<&Value>) -> (bool, Option<String>) {
    match value {
        Some(Value::Bool(b)) => (*b, None),
        Some(Value::String(s)) if !s.is_empty() => (true, Some(s.clone())),
        _ => (false, None),
    }
}

fn opt_bool(value: &Value, field: &str) -> bool {
    value.get(field).and_then(Value::as_bool).unwrap_or(false)
}

fn opt_string(value: &Value, field: &str) -> Option<String> {
    value.get(field).and_then(Value::as_str).map(str::to_owned)
}

fn opt_str_or_vec(value: &Value, field: &str) -> Vec<String> {
    match value.get(field) {
        Some(Value::String(s)) => vec![s.clone()],
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(Value::as_str)
            .map(str::to_owned)
            .collect(),
        _ => Vec::new(),
    }
}

fn opt_f64_vec(value: &Value, field: &str) -> Vec<f64> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_f64).collect())
        .unwrap_or_default()
}

pub(crate) fn parse_f64_map(value: Option<&Value>) -> OrdMap<String, f64> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(num) = v.as_f64() {
                out.insert(k.clone(), num);
            }
        }
    }
    out
}

fn parse_u32_map(value: Option<&Value>) -> OrdMap<String, u32> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(num) = v.as_u64().and_then(|n| u32::try_from(n).ok()) {
                out.insert(k.clone(), num);
            }
        }
    }
    out
}

fn parse_str_map(value: Option<&Value>) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(s) = v.as_str() {
                out.insert(k.clone(), s.to_owned());
            }
        }
    }
    out
}

fn parse_str_vec_map(value: Option<&Value>) -> OrdMap<String, Vec<String>> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            let list = v
                .as_array()
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            out.insert(k.clone(), list);
        }
    }
    out
}

fn parse_nested_f64_map(value: Option<&Value>) -> OrdMap<String, OrdMap<String, f64>> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            out.insert(k.clone(), parse_f64_map(Some(v)));
        }
    }
    out
}

/// Parses `combat_library.items[*].art_tags` (`list[list[str]]`, or flat `list[str]`).
fn parse_art_tags_groups(value: Option<&Value>) -> Vec<Vec<String>> {
    let Some(arr) = value.and_then(Value::as_array) else {
        return Vec::new();
    };
    let mut groups = Vec::new();
    let mut flat = Vec::new();
    for item in arr {
        match item {
            Value::Array(inner) => {
                let tags: Vec<String> = inner
                    .iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect();
                // Preserve positional alignment with `arts[]` even when an inner array is empty.
                groups.push(tags);
            }
            Value::String(s) => flat.push(s.clone()),
            _ => {}
        }
    }
    if !flat.is_empty() {
        groups.push(flat);
    }
    groups
}
