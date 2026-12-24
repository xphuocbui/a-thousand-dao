//! Real `items_treasures.json` treasure consumption helpers used by `turn_cult::use_item`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::linh_can::{LinhCan, element_cycle, weakest_element};
use sim_rules::cultivation::ladder;

use super::turn_cult_items::{apply_tu_vi_gain, base_talent_of, raise_base_talent};
use crate::actions::ActionCtx;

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
                format!("{} is used to unseal a sealed relic.", tdef.name),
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
                p.tam_ma = (p.tam_ma + tm_delta).max(0.0);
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
            let can_stat =
                !stat_k.is_empty() && stat_v > 0.0 && base_talent_of(&person_snap, stat_k) < 100.0;
            let can_life = life_y > 0.0;
            let can_tm = tm_delta < 0.0 && person_snap.tam_ma > 0.0;
            let can_vit = vit_full && person_snap.vitality < 1.0;
            if !can_stat && !can_life && !can_tm && !can_vit {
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
                p.tam_ma = (p.tam_ma + tm_delta).max(0.0);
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
            let can_dd = clear_dd && person_snap.dan_doc > 0.0;
            let can_tm = tm_delta < 0.0 && person_snap.tam_ma > 0.0;
            let can_reset = !reset_keys.is_empty();
            if !can_dd && !can_tm && !can_reset {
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
                p.tam_ma = (p.tam_ma + tm_delta).max(0.0);
            }
            if can_reset && let Some(map) = p.pill_uses.as_mut().and_then(Value::as_object_mut) {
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
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return Err(("no_player", "character missing".to_owned()));
            };
            if missing.is_empty() {
                let target = weakest_element(&lc, gd).unwrap_or_else(|| "moc".to_owned());
                let cur = lc.elements.get(&target).copied().unwrap_or(0.0);
                let next_p = cur + raise;
                if let Some(elems) = p
                    .linh_can
                    .get_or_insert_with(|| json!({"elements": {}}))
                    .get_mut("elements")
                    .and_then(Value::as_object_mut)
                {
                    elems.insert(target.clone(), json!(next_p));
                }
                format!(
                    "consumed {}: deepened {target} root {cur:.0} -> {next_p:.0}",
                    tdef.name
                )
            } else {
                let chosen = target_id
                    .map(str::trim)
                    .filter(|s| missing.iter().any(|m| m == *s))
                    .map(str::to_owned)
                    .unwrap_or_else(|| {
                        let idx = (ctx.rng.randf() * missing.len() as f32) as usize;
                        missing[idx.min(missing.len() - 1)].clone()
                    });
                let (lo, hi) = match fx.get("purity").and_then(DataVal::as_list) {
                    Some(arr) if arr.len() >= 2 => {
                        (arr[0].as_i64().unwrap_or(20), arr[1].as_i64().unwrap_or(35))
                    }
                    _ => (20, 35),
                };
                let span = (hi - lo + 1).max(1);
                let rolled = lo + ((ctx.rng.randf() * span as f32) as i64).min(span - 1);
                if let Some(elems) = p
                    .linh_can
                    .get_or_insert_with(|| json!({"elements": {}}))
                    .get_mut("elements")
                    .and_then(Value::as_object_mut)
                {
                    elems.insert(chosen.clone(), json!(rolled));
                }
                format!("consumed {}: grew new root {chosen} ({rolled})", tdef.name)
            }
        }
        "variant_catalyst" => {
            let vid = fx.get("variant").and_then(DataVal::as_str).unwrap_or("");
            if vid.is_empty() {
                return Err((
                    "invalid_catalyst",
                    format!("{} has no variant target.", tdef.name),
                ));
            }
            let lc = LinhCan::from_person(&person_snap);
            let req_parents = fx
                .get("require_parents")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            if req_parents && !lc.variants.contains_key(&vid.to_owned()) {
                let parents = sim_rules::character::linh_can::variant_parents(gd, vid);
                if !parents.is_empty() && !parents.iter().all(|par| lc.elements.contains_key(par)) {
                    return Err((
                        "missing_parent_roots",
                        format!("{} requires parent root(s) for {vid}.", tdef.name),
                    ));
                }
            }
            let raise = fx.get("raise").and_then(DataVal::as_f64).unwrap_or(10.0);
            let next_p = if let Some(&cur) = lc.variants.get(&vid.to_owned()) {
                (cur + raise).clamp(0.0, 100.0)
            } else {
                let (lo, hi) = match fx.get("purity").and_then(DataVal::as_list) {
                    Some(arr) if arr.len() >= 2 => {
                        (arr[0].as_i64().unwrap_or(25), arr[1].as_i64().unwrap_or(45))
                    }
                    _ => (25, 45),
                };
                let span = (hi - lo + 1).max(1);
                (lo + ((ctx.rng.randf() * span as f32) as i64).min(span - 1)) as f64
            };
            let Some(p) = ctx.db.people.get_mut(pid) else {
                return Err(("no_player", "character missing".to_owned()));
            };
            let root = p
                .linh_can
                .get_or_insert_with(|| json!({"elements": {}, "variants": {}}));
            if let Some(obj) = root.as_object_mut() {
                let vars = obj
                    .entry("variants".to_owned())
                    .or_insert_with(|| json!({}));
                if let Some(vm) = vars.as_object_mut() {
                    vm.insert(vid.to_owned(), json!(next_p));
                }
            }
            format!("absorbed {}: {vid} variant purity {next_p:.0}", tdef.name)
        }
        "abode_vein_core" => {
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
            let d_val = fx.get("density").and_then(DataVal::as_f64).unwrap_or(0.25);
            let push_amt = fx
                .get("push_amount")
                .and_then(DataVal::as_f64)
                .unwrap_or(20.0);
            if let Some(p) = ctx.db.people.get_mut(pid) {
                let key = "abode_vein_cores".to_owned();
                if !p.extras.contains_key(&key) {
                    p.extras.insert(key.clone(), json!([]));
                }
                if let Some(list) = p.extras.get_mut(&key).and_then(Value::as_array_mut) {
                    list.push(
                        json!({"name": tdef.name, "element": el, "dD": d_val, "push": push_amt}),
                    );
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
                let skills = p.skills.get_or_insert_with(OrdMap::new);
                let sk_key = sk.to_owned();
                let mut entry = skills
                    .get(&sk_key)
                    .cloned()
                    .unwrap_or(sim_data::records_entities::SkillEntryRecord { level: 1, xp: 0.0 });
                entry.xp += xp_v;
                while entry.level < 9 && entry.xp >= 100.0 {
                    entry.xp -= 100.0;
                    entry.level += 1;
                }
                skills.insert(sk_key, entry);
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
        "dao_glimpse_slip" => {
            let way_id = target_id
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("");
            let unlocked = crate::views::extract_unlocked_ways(&person_snap);
            if !way_id.is_empty() && unlocked.iter().any(|w| w == way_id) {
                let tv_frac = fx
                    .get("repeat_tu_vi_frac")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.15);
                let tm_delta = fx
                    .get("repeat_tam_ma_delta")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(-5.0);
                let tv_gain = tv_frac
                    * ladder::stage_total_cost(gd, person_snap.realm_index, person_snap.stage);
                let Some(p) = ctx.db.people.get_mut(pid) else {
                    return Err(("no_player", "character missing".to_owned()));
                };
                if tv_gain > 0.0 {
                    let _ = apply_tu_vi_gain(p, gd, tv_gain);
                }
                p.tam_ma = (p.tam_ma + tm_delta).max(0.0);
                format!(
                    "absorbed repeat {}: +{tv_gain:.0} tu_vi, tam_ma {tm_delta:.0}",
                    tdef.name
                )
            } else if !way_id.is_empty() && gd.dao_ways.get_by_key(way_id).is_some() {
                ctx.session.pending_way_glimpse = json!({
                    "slot_key": format!("dao_slip_res:{way_id}"),
                    "way_id": way_id,
                    "offers": [way_id],
                });
                format!("unsealed {} resonance for Way '{way_id}'", tdef.name)
            } else {
                return Err((
                    "needs_way",
                    format!("{} requires selecting a valid Way ID.", tdef.name),
                ));
            }
        }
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
    Ok(msg)
}
