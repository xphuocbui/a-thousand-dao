//! Real `items_recipes.json` pill and `items_treasures.json` treasure consumption helpers
//! used by `turn_cult::use_item`.

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_rules::character::stat_sheet::{SheetContext, build_with_context};

use crate::actions::ActionCtx;

pub(super) fn apply_real_pill_effect(
    pid: PersonId,
    item: &ItemRecord,
    tpl_id: &str,
    gd: &GameData,
    ctx: &mut ActionCtx<'_>,
) -> Result<String, (&'static str, String)> {
    let Some(recipe) = gd.items_recipes.recipes.get_by_key(tpl_id) else {
        return Err((
            "unknown_recipe",
            format!("Unknown pill recipe for '{tpl_id}'."),
        ));
    };
    let fx = &recipe.effect;
    let fx_type = fx
        .get(&"type".to_owned())
        .and_then(DataVal::as_str)
        .unwrap_or("");
    if fx_type == "breakthrough" {
        return Err((
            "use_breakthrough",
            format!("{} is used by the breakthrough command.", recipe.name),
        ));
    }
    if fx_type == "respec" {
        return Err((
            "use_respec",
            format!(
                "{} is used when respeccing Dao Do or Way nodes.",
                recipe.name
            ),
        ));
    }
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return Err(("no_player", "character missing".to_owned()));
    };
    let max_uses = fx
        .get(&"max_uses".to_owned())
        .and_then(DataVal::as_i64)
        .unwrap_or(0);
    let used_so_far = person
        .pill_uses
        .as_ref()
        .and_then(|v| v.get(tpl_id))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if max_uses > 0 && used_so_far >= max_uses {
        return Err((
            "max_uses_reached",
            format!(
                "Your body no longer responds to {} (limit {max_uses}).",
                recipe.name
            ),
        ));
    }
    let owned_items: Vec<ItemRecord> = ctx
        .db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&id| ctx.db.items.get(id).cloned())
        .collect();
    let sheet = build_with_context(
        gd,
        &person,
        &SheetContext {
            items: &owned_items,
            ..SheetContext::default()
        },
        &[],
    );
    let pill_cfg = gd.session_actions.sections.get(&"pill".to_owned());
    let q_step = pill_cfg
        .and_then(|c| c.get("quality_effect_step"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let tox_div = pill_cfg
        .and_then(|c| c.get("toxicity_effect_divisor"))
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0)
        .max(1.0);
    let realm_pen = pill_cfg
        .and_then(|c| c.get("realm_scale_penalty"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let quality = item
        .quality
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);
    let mut m = 1.0 + quality * q_step;
    if person.dan_doc > 0.0 && !sheet.has_flag("dan_doc_no_penalty") {
        let floor_c = if matches!(fx_type, "dan_doc" | "tam_ma" | "dual_cleanse") {
            0.35
        } else {
            0.0
        };
        m *= (1.0 - person.dan_doc / tox_div).max(floor_c);
    }
    m *= sheet.mult("pill_effect_pct");
    if let Some(rs) = fx.get(&"realm_scale".to_owned()).and_then(DataVal::as_str)
        && let Some(r_idx) = sim_combat::tribulation_rules::realm_slug_index(gd, rs)
        && r_idx < person.realm_index
    {
        m *= realm_pen;
    }
    let val = fx
        .get(&"value".to_owned())
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    let tox_resist = (1.0 - sheet.total("dan_doc_resist_pct") * 0.01).clamp(0.0, 2.0);
    let tox_add = recipe.toxicity.max(0.0) * tox_resist;

    let Some(p) = ctx.db.people.get_mut(pid) else {
        return Err(("no_player", "character missing".to_owned()));
    };
    let msg = match fx_type {
        "tu_vi" => {
            let gain = val * m;
            p.tu_vi = (p.tu_vi + gain).max(0.0);
            format!(
                "consumed {}: +{gain:.1} tu_vi (x{m:.2}, dan_doc +{tox_add:.1})",
                recipe.name
            )
        }
        "dan_doc" => {
            let before = p.dan_doc;
            p.dan_doc = (p.dan_doc + val * m).max(0.0);
            format!(
                "consumed {}: dan_doc {before:.1} -> {:.1}",
                recipe.name, p.dan_doc
            )
        }
        "tam_ma" => {
            let before = p.tam_ma;
            p.tam_ma = (p.tam_ma + val * m).max(0.0);
            format!(
                "consumed {}: tam_ma {before:.1} -> {:.1}",
                recipe.name, p.tam_ma
            )
        }
        "heal_pct" => {
            p.vitality = (p.vitality + (val / 100.0) * m).clamp(0.0, 1.0);
            format!(
                "consumed {}: vitality {:.0}%",
                recipe.name,
                p.vitality * 100.0
            )
        }
        "stat" => {
            let st = fx
                .get(&"stat".to_owned())
                .and_then(DataVal::as_str)
                .unwrap_or("");
            let gain = (val * m).round().max(1.0);
            let tp = p.thien_phu.get_or_insert_with(Default::default);
            match st {
                "ngo_tinh" => tp.ngo_tinh = (tp.ngo_tinh + gain).clamp(1.0, 100.0),
                "can_cot" => tp.can_cot = (tp.can_cot + gain).clamp(1.0, 100.0),
                "than_hon" => tp.than_hon = (tp.than_hon + gain).clamp(1.0, 100.0),
                "khi_van" => tp.khi_van = (tp.khi_van + gain).clamp(1.0, 100.0),
                "dao_tam" => tp.dao_tam = (tp.dao_tam + gain).clamp(1.0, 100.0),
                "mi_luc" => tp.mi_luc = (tp.mi_luc + gain).clamp(1.0, 100.0),
                _ => {}
            }
            format!("consumed {}: {st} +{gain:.0}", recipe.name)
        }
        "lifespan" => {
            let gain = val * m;
            p.lifespan_bonus += gain;
            format!("consumed {}: lifespan +{gain:.1} years", recipe.name)
        }
        "purity" | "element_purity" => {
            let mut lc = LinhCan::from_person(p);
            let el = if fx_type == "element_purity" {
                fx.get(&"element".to_owned())
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned()
            } else {
                lc.elements
                    .keys()
                    .next()
                    .cloned()
                    .unwrap_or_else(|| "moc".to_owned())
            };
            let gain = (val * m).round().max(1.0);
            if let Some(cur) = lc.elements.get(&el).copied() {
                let next_p = (cur + gain).clamp(0.0, 100.0);
                lc.elements.insert(el.clone(), next_p);
                if let Some(Value::Object(root)) = p.linh_can.as_mut()
                    && let Some(Value::Object(elems)) = root.get_mut("elements")
                {
                    elems.insert(el.clone(), json!(next_p));
                }
            }
            format!("consumed {}: {el} purity +{gain:.0}", recipe.name)
        }
        "dual_cleanse" => {
            let dd = fx
                .get(&"dan_doc".to_owned())
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0)
                * m;
            let tm = fx
                .get(&"tam_ma".to_owned())
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0)
                * m;
            p.dan_doc = (p.dan_doc + dd).max(0.0);
            p.tam_ma = (p.tam_ma + tm).max(0.0);
            format!(
                "consumed {}: dan_doc {:.1}, tam_ma {:.1}",
                recipe.name, p.dan_doc, p.tam_ma
            )
        }
        _ => format!("consumed {}", recipe.name),
    };
    p.dan_doc = (p.dan_doc + tox_add).max(0.0);
    let uses = p.pill_uses.get_or_insert_with(|| json!({}));
    if let Some(map) = uses.as_object_mut() {
        map.insert(tpl_id.to_owned(), json!(used_so_far + 1));
    }
    Ok(msg)
}

pub(super) fn apply_real_treasure_effect(
    pid: PersonId,
    _item: &ItemRecord,
    tpl_id: &str,
    target_id: Option<&str>,
    gd: &GameData,
    ctx: &mut ActionCtx<'_>,
) -> Result<String, (&'static str, String)> {
    let Some(tdef) = gd.items_treasures.get_by_key(tpl_id) else {
        return Err(("unknown_treasure", format!("Unknown treasure '{tpl_id}'.")));
    };
    let fx = &tdef.effect;
    let fx_type = fx
        .get(&"type".to_owned())
        .and_then(DataVal::as_str)
        .unwrap_or("");
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return Err(("no_player", "character missing".to_owned()));
    };
    let msg = match fx_type {
        "dao_tea" => {
            let tv = fx
                .get(&"tu_vi".to_owned())
                .and_then(DataVal::as_f64)
                .unwrap_or(40.0);
            let tm = fx
                .get(&"tam_ma".to_owned())
                .and_then(DataVal::as_f64)
                .unwrap_or(-8.0);
            p.tu_vi = (p.tu_vi + tv).max(0.0);
            p.tam_ma = (p.tam_ma + tm).max(0.0);
            format!("drank {}: +{tv:.0} tu_vi, tam_ma {tm:.0}", tdef.name)
        }
        "soul_longevity" => {
            let yrs = fx
                .get(&"years".to_owned())
                .or_else(|| fx.get(&"value".to_owned()))
                .and_then(DataVal::as_f64)
                .unwrap_or(20.0);
            p.lifespan_bonus += yrs;
            format!("absorbed {}: +{yrs:.0} lifespan years", tdef.name)
        }
        "targeted_purity" | "add_element" => {
            let el = target_id
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("moc");
            let raise = fx
                .get(&"raise".to_owned())
                .or_else(|| fx.get(&"value".to_owned()))
                .and_then(DataVal::as_f64)
                .unwrap_or(15.0);
            let root = p.linh_can.get_or_insert_with(|| json!({"elements": {}}));
            if let Some(elems) = root.get_mut("elements").and_then(Value::as_object_mut) {
                let cur = elems.get(el).and_then(Value::as_f64).unwrap_or(20.0);
                elems.insert(el.to_owned(), json!((cur + raise).clamp(0.0, 100.0)));
            }
            format!(
                "consumed {}: raised {el} root purity +{raise:.0}",
                tdef.name
            )
        }
        "cleanse_tolerance" => {
            p.dan_doc = (p.dan_doc - 25.0).max(0.0);
            format!(
                "consumed {}: cleansed dan_doc to {:.1}",
                tdef.name, p.dan_doc
            )
        }
        "dao_glimpse_slip" => {
            p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
            format!("studied {}: +1 Dao Do point", tdef.name)
        }
        _ => {
            p.extras
                .insert(format!("treasure_used:{tpl_id}"), Value::Bool(true));
            format!("used treasure {}", tdef.name)
        }
    };
    Ok(msg)
}

pub(super) fn materialize_tribulation_reward(
    pid: PersonId,
    reward_id: &str,
    choice: &Value,
    ctx: &mut ActionCtx<'_>,
) -> (String, String, f64) {
    let kind = choice
        .get("kind")
        .and_then(Value::as_str)
        .unwrap_or("treasure");
    let tpl = choice
        .get("template")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(reward_id);
    let qty = choice
        .get("qty")
        .and_then(Value::as_u64)
        .unwrap_or(1)
        .max(1) as f64;
    let rarity = choice.get("rarity").and_then(Value::as_i64).unwrap_or(3);
    let label = choice
        .get("label")
        .and_then(Value::as_str)
        .unwrap_or(tpl)
        .to_owned();
    let (resolved_name, base_val) = ctx
        .game_data
        .map(|gd| match kind {
            "treasure" => gd
                .items_treasures
                .get_by_key(tpl)
                .map_or((label.clone(), 500.0), |t| (t.name.clone(), t.base_value)),
            "herb" => gd
                .items_herbs
                .herbs
                .get_by_key(tpl)
                .map_or((label.clone(), 100.0), |h| (h.name.clone(), h.base_value)),
            "pill" => gd
                .items_recipes
                .recipes
                .get_by_key(tpl)
                .map_or((label.clone(), 200.0), |r| (r.name.clone(), r.price)),
            _ => gd
                .named_items
                .get_by_key(tpl)
                .map_or((label.clone(), 400.0), |n| (n.name.clone(), 800.0)),
        })
        .unwrap_or((label.clone(), 300.0));

    let raw_iid = ctx.db.alloc_id("items");
    if let Some(iid) = ItemId::from_raw(raw_iid) {
        ctx.db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(pid.to_string()),
                kind: Some(kind.to_owned()),
                name: Some(resolved_name.clone()),
                template_id: Some(tpl.to_owned()),
                qty: Some(qty),
                rarity: Some(rarity),
                value: Some(base_val),
                ..ItemRecord::default()
            },
        );
    }
    (tpl.to_owned(), resolved_name, qty)
}
