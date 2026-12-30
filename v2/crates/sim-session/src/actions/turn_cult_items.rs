//! Real `items_recipes.json` pill and `items_treasures.json` treasure consumption helpers
//! plus full tribulation reward materialization used by `turn_cult`.

use serde_json::{Value, json};
use sim_core::{PersonId, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::linh_can::{LinhCan, weakest_element};
use sim_rules::character::stat_sheet::StatSheet;
use sim_rules::cultivation::rules::{pill_toxicity, tu_vi_step_plan};

use crate::actions::ActionCtx;

/// Delegates to [`crate::views::fight::fight_compile::build_full_sheet`] so pill effects see
/// beasts, side-trees, `at_home`, `at_sect_seat`, and sect halls (RC05-P2-06).
pub(super) fn build_player_sheet(
    person: &PersonRecord,
    gd: &GameData,
    ctx: &ActionCtx<'_>,
) -> StatSheet {
    crate::views::fight::fight_compile::build_full_sheet(
        person,
        ctx.db,
        gd,
        crate::views::fight::fight_compile::CompileGraphs {
            dao_graph: ctx.dao_graph,
            mastery_idx: ctx.mastery_idx,
            way_catalog: ctx.way_catalog,
            ..crate::views::fight::fight_compile::CompileGraphs::default()
        },
    )
}

pub(crate) fn apply_tu_vi_gain(p: &mut PersonRecord, gd: &GameData, gain: f64) -> (i64, i64) {
    let plan = tu_vi_step_plan(p, gd, gain);
    p.level = plan.level;
    p.stage = plan.stage;
    p.tu_vi = plan.tu_vi;
    p.level_peak = p.level_peak.max(plan.level);
    if plan.tree_points_gained > 0 {
        p.tree_points = Some(p.tree_points.unwrap_or(0) + plan.tree_points_gained);
    }
    (plan.levels_gained, plan.tree_points_gained)
}

pub(super) fn base_talent_of(p: &PersonRecord, stat: &str) -> f64 {
    let Some(tp) = p.thien_phu.as_ref() else {
        return 45.0;
    };
    match stat {
        "ngo_tinh" => tp.ngo_tinh,
        "can_cot" => tp.can_cot,
        "than_hon" => tp.than_hon,
        "khi_van" => tp.khi_van,
        "dao_tam" => tp.dao_tam,
        "mi_luc" => tp.mi_luc,
        _ => 45.0,
    }
}

pub(super) fn raise_base_talent(p: &mut PersonRecord, stat: &str, gain: f64) -> f64 {
    let tp = p.thien_phu.get_or_insert_with(Default::default);
    match stat {
        "ngo_tinh" => {
            tp.ngo_tinh = (tp.ngo_tinh + gain).clamp(1.0, 100.0);
            tp.ngo_tinh
        }
        "can_cot" => {
            tp.can_cot = (tp.can_cot + gain).clamp(1.0, 100.0);
            tp.can_cot
        }
        "than_hon" => {
            tp.than_hon = (tp.than_hon + gain).clamp(1.0, 100.0);
            tp.than_hon
        }
        "khi_van" => {
            tp.khi_van = (tp.khi_van + gain).clamp(1.0, 100.0);
            tp.khi_van
        }
        "dao_tam" => {
            tp.dao_tam = (tp.dao_tam + gain).clamp(1.0, 100.0);
            tp.dao_tam
        }
        "mi_luc" => {
            tp.mi_luc = (tp.mi_luc + gain).clamp(1.0, 100.0);
            tp.mi_luc
        }
        _ => 0.0,
    }
}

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
    let fx_type = fx.get("type").and_then(DataVal::as_str).unwrap_or("");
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
    let max_uses = fx.get("max_uses").and_then(DataVal::as_i64).unwrap_or(0);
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

    // Pre-consume refusal guards (never waste pills, dan_doc, or pill_uses for zero effect).
    let close_restr = crate::actions::dao::person_way_close_restrictions(
        &person,
        ctx.db,
        Some(gd),
        ctx.way_catalog,
    );
    let lc_check = LinhCan::from_person(&person);
    match fx_type {
        "stat" => {
            let st = fx.get("stat").and_then(DataVal::as_str).unwrap_or("");
            if base_talent_of(&person, st) >= 100.0 {
                return Err((
                    "already_max",
                    format!("{} can do nothing: {st} is already at 100.", recipe.name),
                ));
            }
        }
        "purity" => {
            let all_max = !lc_check.elements.is_empty()
                && lc_check
                    .elements
                    .keys()
                    .all(|k| lc_check.purity(k) >= 100.0);
            if all_max {
                return Err((
                    "already_max",
                    format!(
                        "{} can do nothing: every root is at full purity.",
                        recipe.name
                    ),
                ));
            }
        }
        "element_purity" => {
            let target_el = fx.get("element").and_then(DataVal::as_str).unwrap_or("");
            if target_el.is_empty() || !lc_check.elements.contains_key(&target_el.to_owned()) {
                return Err((
                    "missing_root",
                    format!("{} requires a {target_el} spiritual root.", recipe.name),
                ));
            }
            if lc_check.purity(target_el) >= 100.0 {
                return Err((
                    "already_max",
                    format!(
                        "{} can do nothing: {target_el} root is already at 100.",
                        recipe.name
                    ),
                ));
            }
        }
        "dan_doc"
            if fx.get("value").and_then(DataVal::as_f64).unwrap_or(0.0) < 0.0
                && person.dan_doc <= 0.0 =>
        {
            return Err((
                "already_clear",
                format!("{} can do nothing: đan độc is already clear.", recipe.name),
            ));
        }
        "tam_ma" if fx.get("value").and_then(DataVal::as_f64).unwrap_or(0.0) < 0.0 => {
            if close_restr.heart_demon_no_meditate {
                return Err((
                    "way_close_forbidden",
                    format!(
                        "{} cannot quiet a heart demon bound by your Way's vow.",
                        recipe.name
                    ),
                ));
            }
            if close_restr.heart_demon_floor > 0.0
                && person.tam_ma <= close_restr.heart_demon_floor + 1e-9
            {
                return Err((
                    "way_close_forbidden",
                    format!(
                        "{} cannot lower heart demon below {:.0}.",
                        recipe.name, close_restr.heart_demon_floor
                    ),
                ));
            }
            if person.tam_ma <= 0.0 {
                return Err((
                    "already_clear",
                    format!("{} can do nothing: tâm ma is already clear.", recipe.name),
                ));
            }
        }
        "heal_pct"
            if fx.get("value").and_then(DataVal::as_f64).unwrap_or(0.0) > 0.0
                && person.vitality >= 1.0 - 1e-6 =>
        {
            return Err((
                "already_full",
                format!("{} can do nothing: vitality is already full.", recipe.name),
            ));
        }
        "dual_cleanse" if person.dan_doc <= 0.0 => {
            if person.tam_ma <= 0.0 {
                return Err((
                    "nothing_to_cleanse",
                    format!(
                        "{} can do nothing: đan độc and tâm ma are already clear.",
                        recipe.name
                    ),
                ));
            }
            if !crate::actions::dao::can_reduce_tam_ma_with_closes(
                person.tam_ma,
                -1.0,
                &close_restr,
            ) {
                return Err((
                    "way_close_forbidden",
                    format!(
                        "{} cannot quiet a heart demon bound by your Way's vow.",
                        recipe.name
                    ),
                ));
            }
        }
        "tu_vi" | "dan_doc" | "tam_ma" | "heal_pct" | "lifespan" | "dual_cleanse" => {}
        _ => {
            return Err((
                "unknown_pill_effect",
                format!("Unknown pill effect '{fx_type}' for {}.", recipe.name),
            ));
        }
    }

    let sheet = build_player_sheet(&person, gd, ctx);
    let pill_cfg = gd.session_actions.sections.get("pill");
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
        .unwrap_or(0.1);
    let cleanse_floor = gd
        .character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get("cleanse_potency_floor"))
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
            cleanse_floor
        } else {
            0.0
        };
        m *= (1.0 - person.dan_doc / tox_div).max(floor_c);
    }
    m *= sheet.mult("pill_effect_pct");
    if let Some(rs) = fx.get("realm_scale").and_then(DataVal::as_str)
        && let Some(r_idx) = sim_combat::tribulation_rules::realm_slug_index(gd, rs)
        && r_idx < person.realm_index
    {
        m *= realm_pen;
    }
    let val = fx.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
    let tox_add = pill_toxicity(
        gd,
        recipe.toxicity.max(0.0),
        sheet.total("dan_doc_resist_pct"),
    );

    let Some(p) = ctx.db.people.get_mut(pid) else {
        return Err(("no_player", "character missing".to_owned()));
    };
    let msg = match fx_type {
        "tu_vi" => {
            let gain = val * m;
            let (lvs, pts) = apply_tu_vi_gain(p, gd, gain);
            format!(
                "consumed {}: +{gain:.1} tu_vi (x{m:.2}, +{lvs} lv, +{pts} pts, dan_doc +{tox_add:.1})",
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
            let raw = (p.tam_ma + val * m).max(0.0);
            p.tam_ma = if val < 0.0 {
                sim_rules::dao::way_closes::apply_heart_demon_floor(
                    raw,
                    close_restr.heart_demon_floor,
                )
            } else {
                raw
            };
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
            let st = fx.get("stat").and_then(DataVal::as_str).unwrap_or("");
            let gain = gmath::roundf(val * m).max(1.0);
            let now = raise_base_talent(p, st, gain);
            format!("consumed {}: {st} +{gain:.0} (now {now:.0})", recipe.name)
        }
        "lifespan" => {
            let gain = val * m;
            p.lifespan_bonus += gain;
            format!("consumed {}: lifespan +{gain:.1} years", recipe.name)
        }
        "purity" | "element_purity" => {
            let lc = LinhCan::from_person(p);
            let el = if fx_type == "element_purity" {
                fx.get("element")
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned()
            } else {
                let Some(w) = weakest_element(&lc, gd) else {
                    return Err((
                        "no_elements",
                        "No spiritual root elements found.".to_owned(),
                    ));
                };
                w
            };
            let gain = gmath::roundf(val * m).max(1.0);
            if let Some(cur) = lc.elements.get(&el).copied() {
                let next_p = (cur + gain).clamp(0.0, 100.0);
                if let Some(Value::Object(root)) = p.linh_can.as_mut()
                    && let Some(Value::Object(elems)) = root.get_mut("elements")
                {
                    elems.insert(el.clone(), json!(next_p));
                }
                let mut rs = crate::views::extract_root_state(p);
                let meta = sim_rules::dao::VariantMeta::from_game_data(gd);
                if !rs.variants.is_empty() {
                    rs.recompute_derived(&meta);
                    let mut vmap = serde_json::Map::new();
                    for (vk, &vv) in rs.variants.iter() {
                        vmap.insert(vk.clone(), json!(vv));
                    }
                    if let Some(Value::Object(root)) = p.linh_can.as_mut() {
                        root.insert("variants".to_owned(), Value::Object(vmap));
                    }
                }
            }
            format!("consumed {}: {el} purity +{gain:.0}", recipe.name)
        }
        "dual_cleanse" => {
            let dd = fx.get("dan_doc").and_then(DataVal::as_f64).unwrap_or(0.0) * m;
            let tm = fx.get("tam_ma").and_then(DataVal::as_f64).unwrap_or(0.0) * m;
            p.dan_doc = (p.dan_doc + dd).max(0.0);
            if !(tm < 0.0 && close_restr.heart_demon_no_meditate) {
                let raw = (p.tam_ma + tm).max(0.0);
                p.tam_ma = if tm < 0.0 {
                    sim_rules::dao::way_closes::apply_heart_demon_floor(
                        raw,
                        close_restr.heart_demon_floor,
                    )
                } else {
                    raw
                };
            }
            format!(
                "consumed {}: dan_doc {:.1}, tam_ma {:.1}",
                recipe.name, p.dan_doc, p.tam_ma
            )
        }
        _ => {
            return Err((
                "unknown_pill_effect",
                format!("Unknown pill effect '{fx_type}'."),
            ));
        }
    };
    p.dan_doc = (p.dan_doc + tox_add).clamp(0.0, 100.0);
    let uses = p.pill_uses.get_or_insert_with(|| json!({}));
    if let Some(map) = uses.as_object_mut() {
        map.insert(tpl_id.to_owned(), json!(used_so_far + 1));
    }
    Ok(msg)
}

/// Applies `dao_glimpse_slip` (`treasure_effects.gd:148-221`, `RC14-5A-15`, `RC14-5A-59`).
pub(super) fn apply_dao_glimpse_slip(
    pid: PersonId,
    item: &ItemRecord,
    person_snap: &PersonRecord,
    tdef: &sim_data::TreasureDef,
    fx: &sim_core::OrdMap<String, DataVal>,
    gd: &GameData,
    ctx: &mut ActionCtx<'_>,
) -> Result<String, (&'static str, String)> {
    use sim_data::EventFlagRecord;
    use sim_rules::dao::way_glimpse::{GlimpseDrawParams, ManualAffinity};

    let bound_way = item
        .extras
        .get("way_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    if let Some(bw) = bound_way
        && gd.dao_ways.get_by_key(bw).is_none()
    {
        return Err((
            "unknown_way",
            format!("{} bears an unreadable Way '{bw}'.", tdef.name),
        ));
    }
    let unlocked = crate::views::extract_unlocked_ways(person_snap);
    if let Some(way_id) = bound_way
        && unlocked.iter().any(|w| w == way_id)
    {
        let res_key = format!("dao_slip_res:{way_id}");
        let flag_id = format!("{pid}:{res_key}");
        let already_res = ctx.db.event_store.get_flag(&flag_id).is_some()
            || person_snap.extras.get(&res_key).and_then(Value::as_bool) == Some(true);
        if !already_res {
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
                p.extras.insert(res_key.clone(), Value::Bool(true));
            }
            ctx.db.event_store.set_flag(EventFlagRecord {
                id: flag_id,
                kind: "flag".to_owned(),
                scope_id: pid.to_string(),
                name: res_key,
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..EventFlagRecord::default()
            });
            return Ok(format!(
                "resonated with already-held Way '{way_id}' via {}: +1 Đạo Đồ point",
                tdef.name
            ));
        }
        let tv_frac = fx
            .get("repeat_tu_vi_frac")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.15);
        let tm_delta = fx
            .get("repeat_tam_ma_delta")
            .and_then(DataVal::as_f64)
            .unwrap_or(-5.0);
        let tv_gain = tv_frac
            * sim_rules::cultivation::ladder::stage_total_cost(
                gd,
                person_snap.realm_index,
                person_snap.stage,
            );
        let close_restr = crate::actions::dao::person_way_close_restrictions(
            person_snap,
            ctx.db,
            Some(gd),
            ctx.way_catalog,
        );
        let Some(p) = ctx.db.people.get_mut(pid) else {
            return Err(("no_player", "character missing".to_owned()));
        };
        if tv_gain > 0.0 {
            let _ = apply_tu_vi_gain(p, gd, tv_gain);
        }
        p.tam_ma = crate::actions::dao::apply_tam_ma_reduction_with_closes(
            p.tam_ma,
            tm_delta,
            &close_restr,
        );
        return Ok(format!(
            "absorbed repeat {}: +{tv_gain:.0} tu_vi, tam_ma {tm_delta:.0}",
            tdef.name
        ));
    }
    if crate::actions::has_pending_value(&ctx.session.pending_way_glimpse) {
        return Err((
            "glimpse_waiting",
            "Resolve your pending Way glimpse first.".to_owned(),
        ));
    }
    // RC15-5A-01: a zero-time slip must never open a competing modal over a pending event/mercy.
    if crate::actions::story::has_real_pending_event(&ctx.session.pending_event) {
        return Err((
            "event_waiting",
            "Resolve the waiting event before unsealing a Way glimpse.".to_owned(),
        ));
    }
    if crate::actions::has_pending_value(&ctx.session.pending_mercy) {
        return Err((
            "mercy_waiting",
            "Choose the mercy outcome before unsealing a Way glimpse.".to_owned(),
        ));
    }
    let min_realm =
        if gd.dao_constants.raw.is_empty() && gd.dao_constants.dao_glimpse_realm_min == 0 {
            1
        } else {
            gd.dao_constants.dao_glimpse_realm_min
        };
    if person_snap.realm_index < i64::from(min_realm) {
        return Err((
            "realm_too_low",
            format!("{} requires a higher realm to comprehend.", tdef.name),
        ));
    }
    let Some(cat) = ctx.way_catalog else {
        return Err((
            "glimpse_unavailable",
            "Dao Way catalog is not loaded.".to_owned(),
        ));
    };
    let wstate = crate::views::dao::way_state_from_person(person_snap, ctx.db);
    let cap_ways = sim_rules::dao::way::max_ways(cat, &wstate);
    if unlocked.len() >= cap_ways {
        return Err((
            "max_ways_reached",
            format!("You already hold the maximum {cap_ways} Ways for this realm."),
        ));
    }
    let Some(slot_key) = sim_rules::dao::way::glimpse_slot_key(cat, &wstate, gd) else {
        return Err((
            "glimpse_already_used",
            "Your Dao Glimpse for this realm is already spent.".to_owned(),
        ));
    };
    let manuals = ManualAffinity::from_person(person_snap, gd);
    if let Some(way_id) = bound_way
        && let Some(wg) = cat.way(way_id)
    {
        let root = crate::views::extract_root_state(person_snap);
        if !sim_rules::dao::way::meets_requirement_with_techs(wg, &root, gd, &manuals.tech_kinds) {
            return Err((
                "requirement_not_met",
                format!("Spiritual root or technique requirements not met for Way '{way_id}'."),
            ));
        }
    }
    let signals = crate::views::dao::build_signals_from_person(
        person_snap,
        ctx.db,
        Some(gd),
        ctx.mastery_idx,
    );
    let focus_category = person_snap
        .extras
        .get("dao_focus_category")
        .and_then(Value::as_str)
        .map(str::trim)
        .unwrap_or("");
    let seed_str = ctx.seed.to_string();
    let mut offers = sim_rules::dao::way::glimpse_offers_with_manuals(
        cat,
        &wstate,
        &signals,
        &manuals,
        gd,
        &GlimpseDrawParams {
            game_seed: &seed_str,
            offer_bonus: 0,
            focus_category,
        },
    );
    if let Some(way_id) = bound_way {
        offers.retain(|w| w != way_id);
        offers.insert(0, way_id.to_owned());
    }
    let max_offer = gd.dao_constants.dao_offer_size.max(1) as usize;
    offers.truncate(max_offer.max(1));
    let Some(primary) = offers.first().cloned() else {
        return Err((
            "no_eligible_ways",
            format!("No eligible Ways remain to glimpse with {}.", tdef.name),
        ));
    };
    let is_fixed_slip = bound_way.is_some();
    ctx.session.pending_way_glimpse = json!({
        "slot_key": slot_key,
        "realm": person_snap.realm_index,
        "source_event": format!("dao_slip:{primary}"),
        "fixed_offer": is_fixed_slip,
        "way_id": primary,
        "offer": offers,
        "offers": offers,
        "rerolls_used": 0,
        "focus_category": focus_category,
    });
    Ok(format!(
        "unsealed {} resonance for Way '{primary}'",
        tdef.name
    ))
}
