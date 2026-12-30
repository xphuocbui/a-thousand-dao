//! Real `items_treasures.json` treasure consumption helpers used by `turn_cult::use_item`.

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::linh_can::{LinhCan, element_cycle, weakest_element};
use sim_rules::cultivation::ladder;

use super::turn_cult_items::{
    apply_dao_glimpse_slip, apply_tu_vi_gain, base_talent_of, raise_base_talent,
};
use crate::actions::ActionCtx;

fn sync_derived_variants(p: &mut PersonRecord, gd: &GameData) {
    let mut rs = crate::views::extract_root_state(p);
    let meta = sim_rules::dao::VariantMeta::from_game_data(gd);
    rs.recompute_derived(&meta);
    let mut vmap = serde_json::Map::new();
    for (vk, &vv) in rs.variants.iter() {
        vmap.insert(vk.clone(), json!(vv));
    }
    if let Some(Value::Object(root)) = p.linh_can.as_mut() {
        root.insert("variants".to_owned(), Value::Object(vmap));
    }
}

pub(super) fn apply_real_treasure_effect(
    pid: PersonId,
    item: &ItemRecord,
    tpl_id: &str,
    target_id: Option<&str>,
    gd: &GameData,
    ctx: &mut ActionCtx<'_>,
) -> Result<String, (&'static str, String)> {
    let Some(tdef) = gd.items_treasures.get_by_key(tpl_id) else {
        return Err(("unknown_treasure", format!("Unknown treasure '{tpl_id}'.")));
    };
    let fx = &tdef.effect;
    let fx_type = fx.get("type").and_then(DataVal::as_str).unwrap_or("");
    let max_uses = fx.get("max_uses").and_then(DataVal::as_i64).unwrap_or(0);
    let Some(person_snap) = ctx.db.people.get(pid).cloned() else {
        return Err(("no_player", "character missing".to_owned()));
    };
    let used_so_far = person_snap
        .pill_uses
        .as_ref()
        .and_then(|v| v.get(tpl_id))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if max_uses > 0 && used_so_far >= max_uses {
        return Err((
            "max_uses_reached",
            format!(
                "Your body can no longer absorb {} (limit {max_uses} per life).",
                tdef.name
            ),
        ));
    }

    let msg = match fx_type {
        "unseal_item" => {
            return Err((
                "unseal_requires_target",
                "The seal finds nothing to open: the Đạo Đồ has no hidden clusters (rule 6, retired)."
                    .to_owned(),
            ));
        }
        "dao_tea" => {
            let tp = fx
                .get("tree_points")
                .and_then(DataVal::as_i64)
                .unwrap_or(0)
                .max(0);
            let stat_k = fx.get("stat").and_then(DataVal::as_str).unwrap_or("");
            let stat_v = fx
                .get("stat_value")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let tm_delta = fx
                .get("tam_ma_delta")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let tv_frac = fx
                .get("tu_vi_frac")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0)
                .max(0.0);
            let tv_gain = if tv_frac > 0.0 {
                tv_frac * ladder::stage_total_cost(gd, person_snap.realm_index, person_snap.stage)
            } else {
                0.0
            };
            let close_restr = crate::actions::dao::person_way_close_restrictions(
                &person_snap,
                ctx.db,
                Some(gd),
                ctx.way_catalog,
            );
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return Err(("no_player", "character missing".to_owned()));
            };
            if tp > 0 {
                p.tree_points = Some(p.tree_points.unwrap_or(0) + tp);
            }
            if !stat_k.is_empty() && stat_v > 0.0 {
                let _ = raise_base_talent(p, stat_k, stat_v);
            }
            if tm_delta < 0.0 && p.tam_ma > 0.0 {
                p.tam_ma = crate::actions::dao::apply_tam_ma_reduction_with_closes(
                    p.tam_ma,
                    tm_delta,
                    &close_restr,
                );
            }
            if tv_gain > 0.0 {
                let _ = apply_tu_vi_gain(p, gd, tv_gain);
            }
            format!(
                "drank {}: +{tp} pts, {stat_k} +{stat_v:.0}, +{tv_gain:.0} tu_vi",
                tdef.name
            )
        }
        "soul_longevity" => {
            let stat_k = fx.get("stat").and_then(DataVal::as_str).unwrap_or("");
            let stat_v = fx
                .get("stat_value")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let life_y = fx
                .get("lifespan_years")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let tm_delta = fx
                .get("tam_ma_delta")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let vit_full = fx
                .get("vitality_full")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            let close_restr = crate::actions::dao::person_way_close_restrictions(
                &person_snap,
                ctx.db,
                Some(gd),
                ctx.way_catalog,
            );
            let can_stat =
                !stat_k.is_empty() && stat_v > 0.0 && base_talent_of(&person_snap, stat_k) < 100.0;
            let can_life = life_y > 0.0;
            let can_tm = crate::actions::dao::can_reduce_tam_ma_with_closes(
                person_snap.tam_ma,
                tm_delta,
                &close_restr,
            );
            let can_vit = vit_full && person_snap.vitality < 1.0;
            if !can_stat && !can_life && !can_tm && !can_vit {
                if tm_delta < 0.0 && person_snap.tam_ma > 0.0 {
                    return Err((
                        "way_close_forbidden",
                        format!(
                            "{} cannot quiet a heart demon bound by your Way's vow.",
                            tdef.name
                        ),
                    ));
                }
                return Err((
                    "already_max",
                    format!(
                        "{} can do nothing: body and soul are already at peak.",
                        tdef.name
                    ),
                ));
            }
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return Err(("no_player", "character missing".to_owned()));
            };
            if can_stat {
                let _ = raise_base_talent(p, stat_k, stat_v);
            }
            if can_life {
                p.lifespan_bonus += life_y;
            }
            if can_tm {
                p.tam_ma = crate::actions::dao::apply_tam_ma_reduction_with_closes(
                    p.tam_ma,
                    tm_delta,
                    &close_restr,
                );
            }
            if can_vit {
                p.vitality = 1.0;
            }
            format!(
                "absorbed {}: +{life_y:.0} lifespan, {stat_k} +{stat_v:.0}",
                tdef.name
            )
        }
        "cleanse_tolerance" => {
            let clear_dd = fx
                .get("dan_doc_clear")
                .and_then(DataVal::as_bool)
                .unwrap_or(true);
            let tm_delta = fx
                .get("tam_ma_delta")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let reset_n = fx
                .get("reset_pill_uses")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(0);
            let mut reset_keys = Vec::new();
            if reset_n > 0
                && let Some(uses_obj) = person_snap.pill_uses.as_ref().and_then(Value::as_object)
            {
                for (rk, rv) in uses_obj {
                    if rv.as_i64().unwrap_or(0) > 0
                        && gd.items_recipes.recipes.get_by_key(rk).is_some_and(|rec| {
                            rec.effect
                                .get("max_uses")
                                .and_then(DataVal::as_i64)
                                .unwrap_or(0)
                                > 0
                        })
                    {
                        reset_keys.push(rk.clone());
                    }
                }
                reset_keys.sort();
            }
            let close_restr = crate::actions::dao::person_way_close_restrictions(
                &person_snap,
                ctx.db,
                Some(gd),
                ctx.way_catalog,
            );
            let can_dd = clear_dd && person_snap.dan_doc > 0.0;
            let can_tm = crate::actions::dao::can_reduce_tam_ma_with_closes(
                person_snap.tam_ma,
                tm_delta,
                &close_restr,
            );
            let can_reset = !reset_keys.is_empty();
            if !can_dd && !can_tm && !can_reset {
                if tm_delta < 0.0 && person_snap.tam_ma > 0.0 {
                    return Err((
                        "way_close_forbidden",
                        format!(
                            "{} cannot quiet a heart demon bound by your Way's vow.",
                            tdef.name
                        ),
                    ));
                }
                return Err((
                    "nothing_to_cleanse",
                    format!("{} finds nothing to cleanse.", tdef.name),
                ));
            }
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return Err(("no_player", "character missing".to_owned()));
            };
            if can_dd {
                p.dan_doc = 0.0;
            }
            if can_tm {
                p.tam_ma = crate::actions::dao::apply_tam_ma_reduction_with_closes(
                    p.tam_ma,
                    tm_delta,
                    &close_restr,
                );
            }
            if can_reset && let Some(map) = p.pill_uses.as_mut().and_then(Value::as_object_mut) {
                // RC14-5A-43: Ease EVERY capped elixir by `reset_n` (`treasure_effects.gd:468`).
                for rk in &reset_keys {
                    let cur = map.get(rk).and_then(Value::as_i64).unwrap_or(0);
                    map.insert(rk.clone(), json!((cur - reset_n).max(0)));
                }
            }
            format!(
                "consumed {}: cleansed dan_doc={}, reset {} elixir(s)",
                tdef.name,
                p.dan_doc,
                reset_keys.len()
            )
        }
        "targeted_purity" => {
            let lc = LinhCan::from_person(&person_snap);
            let el = target_id
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("");
            if el.is_empty() || !lc.elements.contains_key(&el.to_owned()) {
                return Err((
                    "needs_element",
                    format!("{} requires selecting an owned base element.", tdef.name),
                ));
            }
            let cap = fx.get("cap").and_then(DataVal::as_f64).unwrap_or(100.0);
            let raise = fx.get("raise").and_then(DataVal::as_f64).unwrap_or(10.0);
            let cur = lc.elements.get(&el.to_owned()).copied().unwrap_or(0.0);
            if cap > 0.0 && cur >= cap {
                return Err((
                    "already_max",
                    format!("{el} root is already at cap {cap:.0}."),
                ));
            }
            let next_p = if cap < 0.0 {
                cur + raise
            } else {
                (cur + raise).min(cap)
            };
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return Err(("no_player", "character missing".to_owned()));
            };
            if let Some(elems) = p
                .linh_can
                .get_or_insert_with(|| json!({"elements": {}}))
                .get_mut("elements")
                .and_then(Value::as_object_mut)
            {
                elems.insert(el.to_owned(), json!(next_p));
            }
            sync_derived_variants(p, gd);
            format!(
                "consumed {}: raised {el} root {cur:.0} -> {next_p:.0}",
                tdef.name
            )
        }
        "add_element" => {
            let lc = LinhCan::from_person(&person_snap);
            let missing: Vec<String> = element_cycle(gd)
                .into_iter()
                .filter(|e| !lc.elements.contains_key(&(*e).to_owned()))
                .map(str::to_owned)
                .collect();
            let raise = fx.get("raise").and_then(DataVal::as_f64).unwrap_or(8.0);
            if missing.is_empty() {
                let target = weakest_element(&lc, gd).unwrap_or_else(|| "moc".to_owned());
                let cur = lc.elements.get(&target).copied().unwrap_or(0.0);
                if cur >= 100.0 {
                    return Err((
                        "already_max",
                        format!("All roots are already at maximum purity ({target} = {cur:.0})."),
                    ));
                }
                let next_p = (cur + raise).clamp(0.0, 100.0);
                let Some(p) = ctx.db.people.get_mut(pid) else {
                    return Err(("no_player", "character missing".to_owned()));
                };
                if let Some(elems) = p
                    .linh_can
                    .get_or_insert_with(|| json!({"elements": {}}))
                    .get_mut("elements")
                    .and_then(Value::as_object_mut)
                {
                    elems.insert(target.clone(), json!(next_p));
                }
                sync_derived_variants(p, gd);
                format!(
                    "consumed {}: deepened {target} root {cur:.0} -> {next_p:.0}",
                    tdef.name
                )
            } else {
                // RC14-5A-58: Require caller to pick a missing base element (`treasure_effects.gd:71`).
                let Some(chosen) = target_id
                    .map(str::trim)
                    .filter(|s| missing.iter().any(|m| m == *s))
                    .map(str::to_owned)
                else {
                    return Err((
                        "needs_element",
                        format!("{} requires choosing a missing base element.", tdef.name),
                    ));
                };
                let (lo, hi) = match fx.get("purity").and_then(DataVal::as_list) {
                    Some(arr) if arr.len() >= 2 => {
                        (arr[0].as_i64().unwrap_or(20), arr[1].as_i64().unwrap_or(35))
                    }
                    _ => (20, 35),
                };
                let span = (hi - lo + 1).max(1);
                let rolled = lo + ((ctx.rng.randf() * span as f32) as i64).min(span - 1);
                let Some(p) = ctx.db.people.get_mut(pid) else {
                    return Err(("no_player", "character missing".to_owned()));
                };
                if let Some(elems) = p
                    .linh_can
                    .get_or_insert_with(|| json!({"elements": {}}))
                    .get_mut("elements")
                    .and_then(Value::as_object_mut)
                {
                    elems.insert(chosen.clone(), json!(rolled));
                }
                sync_derived_variants(p, gd);
                format!("consumed {}: grew new root {chosen} ({rolled})", tdef.name)
            }
        }
        "variant_catalyst" => {
            // RC14-5A-44: Port oracle `_apply_variant_catalyst` (`treasure_effects.gd:268-333`):
            // enforce `void_max_elements` for `hu_khong`, and boost weakest parent base element +
            // `sync_derived_variants` for derived variants (`bang`/`loi`) so purity sticks.
            let vid = fx.get("variant").and_then(DataVal::as_str).unwrap_or("");
            let vmeta = sim_rules::dao::VariantMeta::from_game_data(gd);
            let Some(vdef) = (!vid.is_empty()).then(|| vmeta.defs.get(vid)).flatten() else {
                return Err((
                    "invalid_catalyst",
                    format!("{} has no valid variant target.", tdef.name),
                ));
            };
            let is_innate = vdef.is_innate;
            let lc = LinhCan::from_person(&person_snap);
            let raise = fx.get("raise").and_then(DataVal::as_f64).unwrap_or(10.0);
            let req_parents = fx
                .get("require_parents")
                .and_then(DataVal::as_bool)
                .unwrap_or(true);
            if let Some(&cur) = lc.variants.get(&vid.to_owned()) {
                if is_innate {
                    if cur >= 100.0 {
                        return Err((
                            "already_max",
                            format!("{vid} variant root is already at maximum purity."),
                        ));
                    }
                    let next_p = (cur + raise).clamp(0.0, 100.0);
                    let Some(p) = ctx.db.people.get_mut(pid) else {
                        return Err(("no_player", "character missing".to_owned()));
                    };
                    if let Some(vm) = p
                        .linh_can
                        .get_or_insert_with(|| json!({"elements": {}, "variants": {}}))
                        .as_object_mut()
                        .and_then(|o| {
                            o.entry("variants".to_owned())
                                .or_insert_with(|| json!({}))
                                .as_object_mut()
                        })
                    {
                        vm.insert(vid.to_owned(), json!(next_p));
                    }
                    sync_derived_variants(p, gd);
                    format!("absorbed {}: {vid} variant purity {next_p:.0}", tdef.name)
                } else {
                    let parents_src = if !vdef.requires.is_empty() {
                        &vdef.requires
                    } else {
                        &vdef.parents
                    };
                    let weakest_p = parents_src
                        .iter()
                        .filter(|re| lc.elements.contains_key(*re))
                        .min_by(|a, b| lc.purity(a).total_cmp(&lc.purity(b)).then_with(|| a.cmp(b)))
                        .cloned();
                    let Some(wp) = weakest_p else {
                        return Err((
                            "requirement_unmet",
                            format!("{} finds no parent root to temper.", tdef.name),
                        ));
                    };
                    let cur_base = lc.elements.get(&wp).copied().unwrap_or(0.0);
                    let next_base = cur_base + raise;
                    let Some(p) = ctx.db.people.get_mut(pid) else {
                        return Err(("no_player", "character missing".to_owned()));
                    };
                    if let Some(elems) = p
                        .linh_can
                        .get_or_insert_with(|| json!({"elements": {}, "variants": {}}))
                        .as_object_mut()
                        .and_then(|o| {
                            o.entry("elements".to_owned())
                                .or_insert_with(|| json!({}))
                                .as_object_mut()
                        })
                    {
                        elems.insert(wp.clone(), json!(next_base));
                    }
                    sync_derived_variants(p, gd);
                    format!(
                        "absorbed {}: deepened {wp} root {cur_base:.0} -> {next_base:.0} for {vid}",
                        tdef.name
                    )
                }
            } else {
                if req_parents {
                    if is_innate {
                        let void_max = gd
                            .character_attributes
                            .sections
                            .get("linh_can")
                            .and_then(|s| s.get("void_max_elements"))
                            .and_then(DataVal::as_i64)
                            .unwrap_or(2);
                        if vid == "hu_khong" && (lc.elements.len() as i64) > void_max {
                            return Err((
                                "requirement_unmet",
                                format!(
                                    "{} requires {void_max} or fewer base roots to awaken {vid}.",
                                    tdef.name
                                ),
                            ));
                        }
                    } else {
                        let reqs = if !vdef.requires.is_empty() {
                            &vdef.requires
                        } else {
                            &vdef.parents
                        };
                        if !reqs.is_empty() && !reqs.iter().all(|par| lc.elements.contains_key(par))
                        {
                            return Err((
                                "missing_parent_roots",
                                format!("{} requires parent root(s) for {vid}.", tdef.name),
                            ));
                        }
                    }
                }
                let init_p = if is_innate {
                    let (lo, hi) = match fx.get("purity").and_then(DataVal::as_list) {
                        Some(arr) if arr.len() >= 2 => {
                            (arr[0].as_i64().unwrap_or(25), arr[1].as_i64().unwrap_or(45))
                        }
                        _ => (25, 45),
                    };
                    let span = (hi - lo + 1).max(1);
                    let rolled =
                        (lo + ((ctx.rng.randf() * span as f32) as i64).min(span - 1)) as f64;
                    rolled.max(sim_rules::character::linh_can::parent_purity(&lc, gd, vid))
                } else {
                    1.0
                };
                let Some(p) = ctx.db.people.get_mut(pid) else {
                    return Err(("no_player", "character missing".to_owned()));
                };
                if let Some(vm) = p
                    .linh_can
                    .get_or_insert_with(|| json!({"elements": {}, "variants": {}}))
                    .as_object_mut()
                    .and_then(|o| {
                        o.entry("variants".to_owned())
                            .or_insert_with(|| json!({}))
                            .as_object_mut()
                    })
                {
                    vm.insert(vid.to_owned(), json!(init_p));
                }
                sync_derived_variants(p, gd);
                let final_p = p
                    .linh_can
                    .as_ref()
                    .and_then(|v| v.get("variants"))
                    .and_then(|vm| vm.get(vid))
                    .and_then(Value::as_f64)
                    .unwrap_or(init_p);
                format!("absorbed {}: {vid} variant purity {final_p:.0}", tdef.name)
            }
        }
        "abode_vein_core" => {
            // RC14-5A-19: Anchor vein core directly into home `place.qi["layer3"]` (read by
            // `ticker/helpers_player.rs:151`) and verify owned cave abode (`treasure_effects.gd:516`).
            let Some(home_id) = person_snap.home_id.as_deref().filter(|s| !s.is_empty()) else {
                return Err((
                    "no_home",
                    format!("{} must be anchored in your cave abode.", tdef.name),
                ));
            };
            if person_snap.location_id.as_deref() != Some(home_id) {
                return Err((
                    "not_at_home",
                    format!("{} must be anchored while at your cave abode.", tdef.name),
                ));
            }
            let Some(home_lid) = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", home_id)
            else {
                return Err((
                    "no_home",
                    format!("{} finds no valid home place.", tdef.name),
                ));
            };
            let el = target_id
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("");
            if !element_cycle(gd).contains(&el) {
                return Err((
                    "needs_element",
                    format!("{} requires selecting a base element.", tdef.name),
                ));
            }
            let Some(home_place) = ctx.db.places.get(home_lid) else {
                return Err((
                    "no_home_qi",
                    format!("{} finds no spirit vein at your abode.", tdef.name),
                ));
            };
            let abode_rec = home_place.qi.as_ref().and_then(|q| q.get("abode"));
            let owns_abode = abode_rec.is_some_and(|ab| {
                ab.get("owner").and_then(Value::as_str) == Some(person_snap.id.as_str())
                    && ab.get("state").and_then(Value::as_str) != Some("ruin")
            }) || (abode_rec.is_none()
                && person_snap.abode_grade.unwrap_or(0) >= 1);
            if !owns_abode {
                return Err((
                    "not_an_abode",
                    format!("{} requires your own established cave abode.", tdef.name),
                ));
            }
            let abode_grade = abode_rec
                .and_then(|ab| ab.get("grade"))
                .and_then(Value::as_i64)
                .or(person_snap.abode_grade)
                .unwrap_or(1)
                .max(1);
            let max_cores = if max_uses > 0 {
                max_uses as usize
            } else {
                abode_grade as usize
            };
            let existing_l3 = home_place
                .qi
                .as_ref()
                .and_then(|q| q.get("layer3"))
                .and_then(Value::as_array);
            let existing_vein_count = existing_l3.map_or(0, |list| {
                list.iter()
                    .filter(|c| {
                        c.get("source").and_then(Value::as_str) == Some("abode_vein_core")
                            || c.get("name").and_then(Value::as_str) == Some(tdef.name.as_str())
                    })
                    .count()
            });
            if existing_vein_count >= max_cores {
                return Err((
                    "vein_core_cap",
                    format!("Your cave abode cannot hold more than {max_cores} vein core(s)."),
                ));
            }
            if existing_l3.is_some_and(|list| {
                list.iter().any(|c| {
                    (c.get("source").and_then(Value::as_str) == Some("abode_vein_core")
                        || c.get("name").and_then(Value::as_str) == Some(tdef.name.as_str()))
                        && (c.get("element").and_then(Value::as_str) == Some(el)
                            || c.get("push")
                                .and_then(Value::as_object)
                                .is_some_and(|pm| pm.contains_key(el)))
                })
            }) {
                return Err((
                    "duplicate_vein_core",
                    format!("Your cave abode already holds a vein core of element '{el}'."),
                ));
            }
            let d_val = fx.get("density").and_then(DataVal::as_f64).unwrap_or(0.25);
            let push_amt = fx
                .get("push_amount")
                .and_then(DataVal::as_f64)
                .unwrap_or(20.0);
            if let Some(pl) = ctx.db.places.get_mut(home_lid) {
                let qi = pl.qi.get_or_insert_with(|| json!({}));
                if let Some(qobj) = qi.as_object_mut() {
                    let l3 = qobj
                        .entry("layer3".to_owned())
                        .or_insert_with(|| Value::Array(Vec::new()));
                    if let Some(arr) = l3.as_array_mut() {
                        arr.push(json!({
                            "name": tdef.name,
                            "source": "abode_vein_core",
                            "active": true,
                            "dD": d_val,
                            "element": el,
                            "push": { el: push_amt },
                        }));
                    }
                }
            }
            format!(
                "anchored {}: +{d_val:.2} density, +{push_amt:.0} {el}",
                tdef.name
            )
        }
        "craft_catalyst" => {
            let sk = fx.get("skill").and_then(DataVal::as_str).unwrap_or("");
            let xp_v = fx
                .get("xp")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0)
                .max(0.0);
            let b_stat = fx.get("bonus_stat").and_then(DataVal::as_str).unwrap_or("");
            let b_val = fx
                .get("bonus_value")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            let dur = fx
                .get("duration_seasons")
                .and_then(DataVal::as_i64)
                .unwrap_or(8)
                .max(1);
            let abs_s = ctx.abs_season();
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return Err(("no_player", "character missing".to_owned()));
            };
            if !sk.is_empty() && xp_v > 0.0 {
                // RC16-5A-12: share canonical quadratic `add_skill_xp` rollover.
                crate::actions::refining::add_skill_xp(p, sk, xp_v, 100.0, 9);
            }
            if !b_stat.is_empty() && b_val != 0.0 {
                let buffs = p.interaction_buffs.get_or_insert_with(|| json!([]));
                if let Some(list) = buffs.as_array_mut() {
                    list.push(json!({"source": tdef.name, "stat": b_stat, "value": b_val, "expires_season": abs_s + dur}));
                }
            }
            format!(
                "consumed {}: +{xp_v:.0} {sk} XP, {b_stat} +{b_val:.0} ({dur} seasons)",
                tdef.name
            )
        }
        "dao_glimpse_slip" => apply_dao_glimpse_slip(pid, item, &person_snap, tdef, fx, gd, ctx)?,
        _ => {
            return Err((
                "unsupported_treasure",
                format!("{} has no usable effect yet.", tdef.name),
            ));
        }
    };

    if max_uses > 0
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        let uses = p.pill_uses.get_or_insert_with(|| json!({}));
        if let Some(map) = uses.as_object_mut() {
            map.insert(tpl_id.to_owned(), json!(used_so_far + 1));
        }
    }
    let _ = crate::codex_discovery::record_codex_discovery(
        ctx.session,
        ctx.db,
        "items",
        tpl_id,
        "known",
    );
    crate::codex_discovery::record_codex_player_variants(ctx.session, ctx.db);
    Ok(msg)
}
