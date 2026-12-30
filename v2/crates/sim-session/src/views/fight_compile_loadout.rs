//! Extracted combat loadout helpers split from `fight_compile.rs` (`<= 780` LOC):
//! `DaoWay.npc_power_mult`, `convert_pct` tag propagation, `free_slots` budgets,
//! combat pill belt, clock anchor resolution, and worn-gear checks (`Flesh Beats Treasure`).
//! Slotted talismans & Phù Bảo live in [`fight_compile_talismans`].

use serde_json::{Value, json};
use sim_combat::compiler::constants::data_val_to_json;
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::cultivation::ladder;
use sim_state::WorldDb;

use super::fight_companions::SCOPE_TO_ENGINE;
pub(super) use super::fight_compile_beast::{
    is_combat_worn_gear, minimal_sim_build_json, strip_body_as_l3_if_worn,
};
use super::fight_compile_extra::is_combat_element;
pub(super) use super::fight_compile_phu_bao::apply_npc_pill_belt;
pub(super) use super::fight_compile_talismans::{
    TalismanCompileCtx, append_slotted_talismans, collect_phu_bao_json,
};
use crate::views::{
    extract_unlocked_ways, extract_way_nodes_open, item_template_id, resolve_clock_abs_season,
};

const DT_TO_EL: &[(&str, &str)] = &[
    ("fire", "fire"),
    ("cold", "water"),
    ("lightning", "thunder"),
    ("force", "wind"),
    ("chaos", "wood"),
    ("light", "light"),
];

/// Optional loadout extras attached by [`finalize_build_json_extras`] (no `#[allow]`, `RC505-P0-21`).
pub(super) struct BuildExtras {
    pub has_worn_gear: bool,
    pub tags: Vec<String>,
    pub meters: Value,
    pub inline_effects: Vec<Value>,
    pub free_slots: Value,
    pub phu_bao: Option<Value>,
    pub max_companions: Option<usize>,
    pub art_guards: Value,
}

/// Resolves the live absolute season from `db.world.w_clock` (avoiding hardcoded `(0, 0)` anchors).
#[must_use]
pub(super) fn resolve_compile_now_season(db: &WorldDb, person: &PersonRecord) -> i64 {
    let clock = db.world.w_clock.as_ref();
    let cy = clock
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .map_or(0, |y| y as i32);
    let cs = clock
        .and_then(|c| c.get("season_i").or_else(|| c.get("season")))
        .and_then(Value::as_i64)
        .map_or(0, |s| s.max(0) as u32);
    let from_clock = resolve_clock_abs_season(cy, cs, db);
    if from_clock > 0 {
        return from_clock;
    }
    person
        .extras
        .get("last_seen_season")
        .and_then(Value::as_i64)
        .unwrap_or(0)
}

/// Port of v1 `DaoWay.npc_power_mult` (`dao_way.gd:3324-3370`).
/// Applies ONLY to non-player, non-beast NPCs who have `ways_unlocked` without explicit `way_nodes_open`.
#[must_use]
pub(super) fn npc_power_mult(person: &PersonRecord, gd: &GameData) -> f64 {
    if person.is_player || person.is_beast {
        return 1.0;
    }
    let unlocked = extract_unlocked_ways(person);
    if unlocked.is_empty() {
        return 1.0;
    }
    let open_map = extract_way_nodes_open(person);
    if open_map.values().any(|v| !v.is_empty()) {
        return 1.0;
    }
    let lv = if person.level > 0 {
        person.level
    } else {
        ladder::stage_first_level(gd, person.realm_index, person.stage)
    };
    let pts_total = ladder::points_total(gd, lv);
    if pts_total <= 0 {
        return 1.0;
    }
    let dc = &gd.dao_constants;
    let c_cost = dc.dao_node_cost.max(1) as i64;
    let n_count = dc.dao_node_count.max(2) as i64;
    let c_dao = (n_count - 1) * c_cost;
    let dao_premium = if dc.dao_premium > 0.0 {
        dc.dao_premium
    } else {
        1.0
    };
    let share = dc.npc_dao_share.clamp(0.0, 0.99);
    let mut p_npc = ((share * pts_total as f64).floor() as i64).min(c_dao);
    let mut map_points = pts_total - p_npc;
    if map_points <= 0 {
        p_npc = (pts_total - 1).max(0);
        map_points = pts_total - p_npc;
    }
    if map_points > 0 {
        (map_points as f64 + dao_premium * p_npc as f64) / map_points as f64
    } else {
        1.0
    }
}

/// Propagates `StatSheet` `convert_pct` scoped lines (e.g. `physical>fire` >= 15%) onto `phys` arts
/// (`fighter_compiler.gd:359-425`).
pub(super) fn apply_sheet_convert_tags(arts: &mut [Value], sheet: &StatSheet, gd: &GameData) {
    let mut conv_totals: OrdMap<String, f64> = OrdMap::new();
    for m in sheet.scoped_lines() {
        if m.stat != "convert_pct" || m.kind == sim_rules::character::ModKind::Item {
            continue;
        }
        for sc in &m.scope {
            let low = sc.trim().to_ascii_lowercase();
            if let Some(tgt) = low.strip_prefix("physical>") {
                let prev = conv_totals.get(tgt).copied().unwrap_or(0.0);
                conv_totals.insert(tgt.to_owned(), prev + m.value);
            }
        }
    }
    let mut grant_els: Vec<String> = Vec::new();
    for (tgt, total) in conv_totals.iter() {
        if *total < 15.0 - 1e-9 {
            continue;
        }
        let eng_el = SCOPE_TO_ENGINE
            .iter()
            .find(|(vi, _)| *vi == tgt.as_str())
            .map(|(_, eng)| *eng)
            .or_else(|| {
                DT_TO_EL
                    .iter()
                    .find(|(dt, _)| *dt == tgt.as_str())
                    .map(|(_, eng)| *eng)
            })
            .unwrap_or(tgt.as_str());
        if is_combat_element(eng_el) && !grant_els.iter().any(|e| e == eng_el) {
            grant_els.push(eng_el.to_owned());
        }
    }
    if grant_els.is_empty() {
        return;
    }
    for raw_a in arts.iter_mut() {
        let Some(ad) = raw_a.as_object_mut() else {
            continue;
        };
        let lib_id = ad
            .get("lib")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let base_art = (!lib_id.is_empty())
            .then(|| gd.combat_arts.get_by_key(&lib_id))
            .flatten();
        let kind_s = ad
            .get("kind")
            .and_then(Value::as_str)
            .or_else(|| base_art.map(|b| b.kind.as_str()))
            .unwrap_or("phys");
        if kind_s != "phys" {
            continue;
        }
        let cur_el = ad
            .get("element")
            .and_then(Value::as_str)
            .or_else(|| base_art.map(|b| b.element.as_str()))
            .unwrap_or("")
            .to_owned();
        let mut ex_els: Vec<String> = ad
            .get("extra_elements")
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .or_else(|| {
                base_art.and_then(|b| {
                    b.fields
                        .get("extra_elements")
                        .and_then(DataVal::as_list)
                        .map(|l| {
                            l.iter()
                                .filter_map(DataVal::as_str)
                                .map(str::to_owned)
                                .collect()
                        })
                })
            })
            .unwrap_or_default();
        let mut tags: Vec<String> = ad
            .get("tags")
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .or_else(|| base_art.map(|b| b.tags.clone()))
            .unwrap_or_default();
        let mut changed = false;
        for ge in &grant_els {
            if cur_el != *ge && !ex_els.iter().any(|x| x == ge) {
                ex_els.push(ge.clone());
                changed = true;
            }
            if !tags.iter().any(|x| x == ge) {
                tags.push(ge.clone());
                changed = true;
            }
        }
        if changed {
            if !ex_els.is_empty() {
                ad.insert("extra_elements".to_owned(), json!(ex_els));
            }
            ad.insert("tags".to_owned(), json!(tags));
        }
    }
}

/// Attaches optional loadout sections onto the compiled build JSON (`RC505-P0-21`).
pub(super) fn finalize_build_json_extras(out: &mut Value, ex: BuildExtras) {
    if ex.has_worn_gear {
        out["has_worn_gear"] = json!(true);
    }
    if !ex.tags.is_empty() {
        out["tags"] = json!(ex.tags);
    }
    if ex.meters.as_object().is_some_and(|m| !m.is_empty()) {
        out["meters"] = ex.meters;
    }
    if !ex.inline_effects.is_empty() {
        out["effects"] = Value::Array(ex.inline_effects);
    }
    if ex.free_slots.as_object().is_some_and(|m| !m.is_empty()) {
        out["free_slots"] = ex.free_slots;
    }
    if let Some(pb) = ex.phu_bao {
        out["phu_bao"] = pb;
    }
    if let Some(mc) = ex.max_companions {
        out["max_companions"] = json!(mc);
    }
    if ex.art_guards.as_object().is_some_and(|m| !m.is_empty()) {
        out["art_guards"] = ex.art_guards;
    }
}

/// Bundled context for [`append_combat_belt_pills`].
pub(super) struct BeltPillCtx<'a> {
    pub person: &'a PersonRecord,
    pub owned_items: &'a [ItemRecord],
    pub gd: &'a GameData,
    pub sheet: &'a StatSheet,
    pub belt_cap: usize,
    pub explicit_belt_pills: Option<&'a [String]>,
    pub is_blind: bool,
    pub for_ranking: bool,
}

fn read_pill_quality(it: &ItemRecord) -> i64 {
    it.quality
        .as_ref()
        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
        .or_else(|| it.extras.get("quality").and_then(Value::as_i64))
        .unwrap_or(0)
        .clamp(0, 3)
}

fn pill_recipe_id(it: &ItemRecord) -> &str {
    item_template_id(it).unwrap_or("")
}

fn is_usable_belt_pill(it: &ItemRecord) -> bool {
    it.kind.as_deref() == Some("pill")
        && it.qty.unwrap_or(1.0) > 0.0
        && !it.reserved.unwrap_or(false)
        && !it.consigned.unwrap_or(false)
        && crate::views::is_item_not_lost_or_destroyed(it)
}

/// Port of v1 `fighter_compiler.gd:522-708`: compiles `combat_belt` pills with typed `quality`
/// (`0..=3`) + `pill_effect_pct` scaling, `claimed_qty_by_item` multi-copy claiming (`RC14-5C-24`),
/// canonical `"combat_belt:{rid}"` / `"combat_belt:{rid}#{n}"` IDs (`RC14-5C-23`), explicit
/// `FightCompileContext.belt_pills` (`RC14-5C-21`), and blind/rankings exclusion (`RC14-5C-05`).
pub(super) fn append_combat_belt_pills(ctx: BeltPillCtx<'_>, inline_effects: &mut Vec<Value>) {
    let BeltPillCtx {
        person,
        owned_items,
        gd,
        sheet,
        belt_cap,
        explicit_belt_pills,
        is_blind,
        for_ranking,
    } = ctx;
    if is_blind || for_ranking || belt_cap == 0 {
        return;
    }
    let extract_token = |v: &Value| -> Option<String> {
        v.as_str()
            .or_else(|| {
                v.as_object().and_then(|m| {
                    m.get("item_id")
                        .or_else(|| m.get("recipe_id"))
                        .or_else(|| m.get("template_id"))
                        .or_else(|| m.get("template"))
                        .and_then(Value::as_str)
                })
            })
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    let mut raw_tokens: Vec<String> = Vec::new();
    if let Some(explicit) = explicit_belt_pills {
        for tok in explicit {
            let trimmed = tok.trim();
            if !trimmed.is_empty() {
                raw_tokens.push(trimmed.to_owned());
            }
        }
    } else {
        let fp = person.extras.get("fight_prep").and_then(Value::as_object);
        let multi_arr = fp
            .and_then(|m| m.get("combat_belt_pills"))
            .or_else(|| person.extras.get("combat_belt_pills"))
            .and_then(Value::as_array);
        if let Some(arr) = multi_arr {
            for v in arr {
                if let Some(tok) = extract_token(v) {
                    raw_tokens.push(tok);
                }
            }
        }
        if raw_tokens.is_empty()
            && let Some(single) = fp
                .and_then(|m| m.get("combat_belt_pill"))
                .or_else(|| person.extras.get("combat_belt_pill"))
                .and_then(extract_token)
        {
            // Expand single armed pill across extra `free_slots.pill` slots (`fighter_compiler.gd:686-690`).
            for _ in 0..belt_cap {
                raw_tokens.push(single.clone());
            }
        }
    }

    if crate::actions::dao::belt_pills_vow_blocked(person, is_blind, for_ranking) {
        return;
    }
    let mut claimed_qty_by_item: OrdMap<String, i64> = OrdMap::new();
    let mut resolved: Vec<(&ItemRecord, &str, &OrdMap<String, DataVal>)> = Vec::new();
    for tok in &raw_tokens {
        if resolved.len() >= belt_cap {
            break;
        }
        let avail_qty = |x: &ItemRecord| -> i64 {
            let total = gmath::floori(x.qty.unwrap_or(1.0)).max(0);
            let used = claimed_qty_by_item.get(&x.id).copied().unwrap_or(0);
            total - used
        };
        let matched = owned_items
            .iter()
            .find(|x| x.id == *tok && is_usable_belt_pill(x) && avail_qty(x) > 0)
            .or_else(|| {
                let mut cands: Vec<&ItemRecord> = owned_items
                    .iter()
                    .filter(|x| {
                        is_usable_belt_pill(x)
                            && avail_qty(x) > 0
                            && pill_recipe_id(x) == tok.as_str()
                    })
                    .collect();
                cands.sort_by(|a, b| {
                    read_pill_quality(b)
                        .cmp(&read_pill_quality(a))
                        .then_with(|| a.id.cmp(&b.id))
                });
                cands.into_iter().next()
            });
        let Some(it) = matched else {
            continue;
        };
        let rid = pill_recipe_id(it);
        let Some(rdef) = gd.items_recipes.recipes.get_by_key(rid) else {
            continue;
        };
        let Some(cb) = rdef.combat_belt.as_ref() else {
            continue;
        };
        let prev = claimed_qty_by_item.get(&it.id).copied().unwrap_or(0);
        claimed_qty_by_item.insert(it.id.clone(), prev + 1);
        resolved.push((it, rid, cb));
    }

    let multi_slot = resolved.len() > 1;
    let pill_eff_pct = sheet.total("pill_effect_pct");
    let mut seen_rids: OrdMap<String, usize> = OrdMap::new();
    for (slot_idx, (it, rid, cb)) in resolved.into_iter().enumerate() {
        let occ = seen_rids.get(rid).copied().unwrap_or(0) + 1;
        seen_rids.insert(rid.to_owned(), occ);
        let eff_id = if occ == 1 {
            format!("combat_belt:{rid}")
        } else {
            format!("combat_belt:{rid}#{occ}")
        };
        let eff_dv = cb.get("effect");
        if let Some(eff_val) = eff_dv
            && eff_val.as_map().is_some()
        {
            let mut eff_json = data_val_to_json(eff_val);
            if eff_json.get("id").is_none() {
                eff_json["id"] = json!(eff_id);
            }
            inline_effects.push(eff_json);
            continue;
        }
        let Some(eff_kind) = eff_dv
            .and_then(DataVal::as_str)
            .map(|s| s.trim().to_ascii_lowercase())
        else {
            continue;
        };
        let trigger_k = cb
            .get("trigger")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .trim()
            .to_ascii_lowercase();
        let threshold = cb.get("threshold").and_then(DataVal::as_f64).unwrap_or(0.0);
        let base_val = cb.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
        let quality = read_pill_quality(it);
        let scale = (1.0 + 0.15 * quality as f64) * (1.0 + pill_eff_pct / 100.0).max(0.5);
        let mut eff_val = base_val * scale;
        if eff_kind == "cleanse_debuffs" {
            eff_val = eff_val.round().max(1.0);
        }
        let mut conds = match trigger_k.as_str() {
            "hp_below" => vec![json!({"read": "own.hp_share", "op": "<=", "value": threshold})],
            "qi_below" => vec![json!({"read": "own.qi_share", "op": "<=", "value": threshold})],
            "debuffs_gte" => {
                vec![json!({"read": "own.cleansable", "op": ">=", "value": threshold})]
            }
            _ => continue,
        };
        if multi_slot {
            conds.push(json!({"read": "tag.belt_pill_cd", "op": "==", "value": 0}));
        }
        if slot_idx > 0 && eff_kind == "soul_shield_pct" {
            conds.push(json!({"read": "own.body_shield_share", "op": "<=", "value": 0.05}));
        }
        let mut do_actions = if slot_idx == 0
            && matches!(
                eff_kind.as_str(),
                "heal_hp_pct" | "gain_qi_pct" | "cleanse_debuffs"
            ) {
            vec![json!({"burn_pill": {"belt_effect": eff_kind, "value": eff_val}})]
        } else {
            match eff_kind.as_str() {
                "heal_hp_pct" => vec![json!({"heal": {"share": eff_val}})],
                "gain_qi_pct" => vec![json!({"gain_qi": {"share": eff_val}})],
                "cleanse_debuffs" => vec![
                    json!({"cleanse": {"n": eff_val}}),
                    json!({"cleanse": {"curses": 1}}),
                ],
                "soul_shield_pct" => vec![
                    json!({"shield": {"body": eff_val}}),
                    json!({
                        "mod": {
                            "for": 8.0,
                            "body_stops_soul": eff_val.min(0.30),
                            "soul_res": (eff_val * 100.0).round(),
                        }
                    }),
                ],
                _ => continue,
            }
        };
        if multi_slot {
            do_actions.push(json!({"ground_tag": {"tag": "belt_pill_cd", "for": 3.0}}));
        }
        inline_effects.push(json!({
            "id": eff_id,
            "on": "pulse",
            "limit": { "per_fight": 1 },
            "if": conds,
            "do": do_actions,
        }));
    }
}

fn fnv_mix(hash: &mut u64, bytes: &[u8]) {
    for &b in bytes {
        *hash ^= u64::from(b);
        *hash = hash.wrapping_mul(0x0100_0000_01b3);
    }
    *hash ^= 0xff;
    *hash = hash.wrapping_mul(0x0100_0000_01b3);
}

fn fnv_mix_usize(hash: &mut u64, n: usize) {
    fnv_mix(hash, &(n as u64).to_le_bytes());
}

fn fnv_mix_f64(hash: &mut u64, f: f64) {
    fnv_mix(hash, &f.to_bits().to_le_bytes());
}

fn fnv_mix_dataval(hash: &mut u64, dv: &DataVal) {
    match dv {
        DataVal::Null => fnv_mix(hash, &[0]),
        DataVal::Bool(b) => fnv_mix(hash, &[1, u8::from(*b)]),
        DataVal::Int(i) => {
            fnv_mix(hash, &[2]);
            fnv_mix(hash, &i.to_le_bytes());
        }
        DataVal::Float(f) => {
            fnv_mix(hash, &[3]);
            fnv_mix_f64(hash, *f);
        }
        DataVal::Str(s) => {
            fnv_mix(hash, &[4]);
            fnv_mix(hash, s.as_bytes());
        }
        DataVal::List(list) => {
            fnv_mix(hash, &[5]);
            fnv_mix_usize(hash, list.len());
            for item in list {
                fnv_mix_dataval(hash, item);
            }
        }
        DataVal::Map(map) => {
            fnv_mix(hash, &[6]);
            fnv_mix_usize(hash, map.len());
            for (k, v) in map.iter() {
                fnv_mix(hash, k.as_bytes());
                fnv_mix_dataval(hash, v);
            }
        }
    }
}

/// Content digest covering every combat-critical `GameData` table/constant (`RC5C-P2-05`).
#[must_use]
pub(crate) fn combat_env_digest(gd: &GameData) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    fnv_mix(&mut h, gd.version.as_bytes());
    fnv_mix(&mut h, gd.dao_do_map.map_sha256.as_bytes());
    fnv_mix_usize(&mut h, gd.combat_effects.len());
    for (_, k, eff) in gd.combat_effects.iter() {
        fnv_mix(&mut h, k.as_bytes());
        fnv_mix(&mut h, eff.rule.as_bytes());
        fnv_mix(
            &mut h,
            &[
                u8::from(eff.body_as_l3),
                u8::from(eff.not_run),
                u8::from(eff.no_ward),
                u8::from(eff.disable_full_set),
                u8::from(eff.diagram_always),
                u8::from(eff.carried_ground),
            ],
        );
        if let Some(mcd) = eff.free_slots_min_cd {
            fnv_mix_f64(&mut h, mcd);
        }
        for (fk, &fv) in eff.free_slots.iter() {
            fnv_mix(&mut h, fk.as_bytes());
            fnv_mix(&mut h, &fv.to_le_bytes());
        }
        for ln in eff.lines.iter().chain(eff.static_mods.iter()) {
            fnv_mix(&mut h, ln.key.as_bytes());
            fnv_mix_f64(&mut h, ln.value);
            fnv_mix_usize(&mut h, ln.scope.len());
        }
        for (pk, &pv) in eff.pool_more.iter() {
            fnv_mix(&mut h, pk.as_bytes());
            fnv_mix_f64(&mut h, pv);
        }
        fnv_mix_usize(&mut h, eff.records.len());
        for rec in &eff.records {
            fnv_mix(&mut h, rec.id.as_bytes());
            fnv_mix(&mut h, rec.on.as_bytes());
            for act in &rec.actions {
                fnv_mix(&mut h, act.verb.as_bytes());
                fnv_mix_dataval(&mut h, &act.payload);
            }
        }
    }
    fnv_mix_usize(&mut h, gd.combat_arts.len());
    for (_, k, art) in gd.combat_arts.iter() {
        fnv_mix(&mut h, k.as_bytes());
        fnv_mix(&mut h, art.element.as_bytes());
        fnv_mix(&mut h, art.kind.as_bytes());
        fnv_mix(&mut h, &art.cooldown.to_bits().to_le_bytes());
        fnv_mix(&mut h, &art.cost_share.to_bits().to_le_bytes());
        for (fk, fv) in art.fields.iter() {
            fnv_mix(&mut h, fk.as_bytes());
            fnv_mix_dataval(&mut h, fv);
        }
    }
    fnv_mix_usize(&mut h, gd.combat_items.len());
    for (_, k, it) in gd.combat_items.iter() {
        fnv_mix(&mut h, k.as_bytes());
        for m in &it.modifiers {
            fnv_mix(&mut h, m.key.as_bytes());
            fnv_mix_f64(&mut h, m.value);
        }
        for av in it.arts.iter().chain(it.effects.iter()) {
            fnv_mix_dataval(&mut h, av);
        }
        for w in &it.wards {
            fnv_mix(&mut h, w.id.as_bytes());
            for (fk, fv) in w.fields.iter() {
                fnv_mix(&mut h, fk.as_bytes());
                fnv_mix_dataval(&mut h, fv);
            }
        }
    }
    fnv_mix_usize(&mut h, gd.items_sets.sets.len());
    fnv_mix(&mut h, &gd.items_sets.set_bonus_min_pieces.to_le_bytes());
    for (_, k, st) in gd.items_sets.sets.iter() {
        fnv_mix(&mut h, k.as_bytes());
        fnv_mix_usize(&mut h, st.pieces.len());
        for b in &st.bonuses {
            fnv_mix(&mut h, &b.pieces.to_le_bytes());
            for m in &b.mods {
                fnv_mix(&mut h, m.stat.as_bytes());
                fnv_mix_f64(&mut h, m.value);
            }
            for (fk, fv) in b.fields.iter() {
                fnv_mix(&mut h, fk.as_bytes());
                fnv_mix_dataval(&mut h, fv);
            }
        }
    }
    for mk in &gd.combat_engine.mod_keys {
        fnv_mix(&mut h, mk.as_bytes());
    }
    for (k, v) in gd.combat_engine.k.iter() {
        fnv_mix(&mut h, k.as_bytes());
        fnv_mix_dataval(&mut h, v);
    }
    for &v in gd
        .combat_engine
        .u
        .iter()
        .chain(gd.combat_engine.supp.iter())
        .chain(gd.combat_engine.block_unit.iter())
    {
        fnv_mix_f64(&mut h, v);
    }
    for (k, v) in gd
        .combat_engine
        .elem_type
        .iter()
        .chain(gd.combat_engine.tick_type.iter())
        .chain(gd.combat_engine.event_alias.iter())
    {
        fnv_mix(&mut h, k.as_bytes());
        fnv_mix(&mut h, v.as_bytes());
    }
    for (k, st) in gd.combat_engine.status.iter() {
        fnv_mix(&mut h, k.as_bytes());
        fnv_mix_f64(&mut h, st.c_tick);
        for (fk, fv) in st.fields.iter() {
            fnv_mix(&mut h, fk.as_bytes());
            fnv_mix_dataval(&mut h, fv);
        }
    }
    for (k, v) in gd
        .combat_rules
        .fighter_pools
        .iter()
        .chain(gd.combat_rules.fighter_gear.iter())
        .chain(gd.combat_rules.beast.iter())
        .chain(gd.combat_library_meta.constants.iter())
        .chain(gd.combat_library_meta.file_defaults.iter())
        .chain(gd.combat_library_meta.build_defaults.iter())
    {
        fnv_mix(&mut h, k.as_bytes());
        fnv_mix_dataval(&mut h, v);
    }
    fnv_mix_usize(&mut h, gd.realms.len());
    for (_, rid, rm) in gd.realms.iter() {
        fnv_mix(&mut h, rid.as_bytes());
        fnv_mix_f64(&mut h, rm.power_base);
    }
    fnv_mix_usize(&mut h, gd.combat_library_meta.typical.len());
    for tv in &gd.combat_library_meta.typical {
        fnv_mix_dataval(&mut h, tv);
    }
    h
}

pub(super) struct PostBuildCtx<'a> {
    pub person: &'a PersonRecord,
    pub db: &'a WorldDb,
    pub gd: &'a GameData,
    pub sheet: &'a StatSheet,
    pub held_effects: &'a [String],
    pub tech_effects: &'a [Value],
    pub r: usize,
    pub art_cap: usize,
    pub diagram_always: bool,
    pub situation: &'a str,
    pub is_blind: bool,
    pub for_ranking: bool,
    pub pure_arena: bool,
    pub exclude_belt_pills: bool,
    pub body_opt: Option<Value>,
}

pub(super) fn apply_post_build_steps(out: &mut Value, ctx: PostBuildCtx<'_>) {
    let close_restr =
        sim_rules::dao::way_closes::collect_way_close_restrictions(ctx.gd, ctx.held_effects);
    super::fight_compile_slots::apply_track_c_post_json(
        ctx.person,
        ctx.gd,
        ctx.situation,
        ctx.diagram_always,
        out,
    );
    if ctx.pure_arena
        && let Some(obj) = out.as_object_mut()
    {
        obj.remove("prep_choices");
    }
    if !(ctx.is_blind || ctx.pure_arena || ctx.exclude_belt_pills) {
        apply_npc_pill_belt(
            ctx.person,
            ctx.held_effects,
            ctx.tech_effects,
            ctx.r,
            ctx.for_ranking,
            out,
        );
    }
    let carried_ground_share = out
        .get("life")
        .and_then(|l| l.get("carried_ground_share"))
        .and_then(Value::as_f64);
    if let Some(diag_pay) = super::fight_compile_extra::build_diagram_panel_payload(
        super::fight_compile_extra::DiagramPayloadCtx {
            person: ctx.person,
            db: ctx.db,
            gd: ctx.gd,
            sheet: ctx.sheet,
            slots_cap: ctx.art_cap,
            has_diagram_always_effect: ctx.diagram_always,
            situation: ctx.situation,
            for_ranking: ctx.for_ranking,
            pure_arena: ctx.pure_arena,
            no_ground_formations: close_restr.no_ground_formations,
            carried_ground_share,
        },
    ) {
        out["diagram"] = diag_pay;
    }
    if let Some(body_obj) = ctx.body_opt {
        out["body"] = body_obj;
    }
}
