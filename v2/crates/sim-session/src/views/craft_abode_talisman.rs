//! Live `TalismanDetailView` builder split from `craft_abode_workshop.rs` (`<= 780` LOC).

use serde_json::Value;
use sim_api::{TalismanDetailView, TalismanItemDto, TalismanPatternDto};
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

use super::super::super::{
    is_item_not_lost_or_destroyed, item_template_id, json_str, resolve_person_id,
};
use super::{collect_sealable_arts, home_work_eff_level};
use crate::views::fight::fight_compile::CompileGraphs;

/// Builds live [`TalismanDetailView`] from player talisman items and `GameData`.
#[must_use]
pub fn build_talisman_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> TalismanDetailView {
    build_talisman_detail_with_graphs(session, db, gd, CompileGraphs::default())
}

/// Builds live [`TalismanDetailView`] using cached [`CompileGraphs`] (`RC-W4R7-06`).
#[must_use]
pub fn build_talisman_detail_with_graphs(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> TalismanDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();

    // Note: talisman skill key comes from `data.crafting_talismans.config["skill"]` (`"phu_luc"`).
    // `TalismanPatternDto` carries no chance field, so no wasted `plan_draw` evaluation runs here.
    let mut patterns: Vec<TalismanPatternDto> = gd
        .map(|data| {
            data.crafting_talismans
                .talismans
                .iter()
                .map(|(_, key, t)| {
                    let req_pat = t
                        .fields
                        .get("requires_pattern")
                        .and_then(DataVal::as_bool)
                        .unwrap_or(false);
                    let known = !req_pat
                        || person.is_some_and(|p| {
                            p.known_talisman_patterns
                                .iter()
                                .any(|v| v.as_str() == Some(key))
                        });
                    let is_pb = t.fields.get("category").and_then(DataVal::as_str)
                        == Some("phu_bao")
                        || t.fields.get("use").and_then(DataVal::as_str) == Some("phu_bao");
                    let tier = t
                        .fields
                        .get("fixed_tier")
                        .or_else(|| t.fields.get("tier"))
                        .and_then(DataVal::as_f64)
                        .map_or(0, |n| n.max(0.0) as u32);
                    let tier_mode = t
                        .fields
                        .get("tier_mode")
                        .and_then(DataVal::as_str)
                        .unwrap_or("scaled");
                    let is_scaled = tier_mode != "fixed" && !is_pb;
                    let min_level = t
                        .fields
                        .get("min_level")
                        .or_else(|| t.fields.get("min_skill"))
                        .and_then(DataVal::as_i64)
                        .unwrap_or(0) as i32;
                    let max_tier = t
                        .fields
                        .get("max_tier")
                        .and_then(DataVal::as_i64)
                        .map_or(if is_scaled { 4 } else { tier }, |n| n.max(0) as u32);
                    let use_str = t.fields.get("use").and_then(DataVal::as_str).unwrap_or("");
                    let cat_str = t
                        .fields
                        .get("category")
                        .and_then(DataVal::as_str)
                        .unwrap_or("");
                    let is_combat_slottable = !is_pb
                        && matches!(use_str, "combat" | "dual" | "fight_prep" | "")
                        && !matches!(cat_str, "utility" | "breakthrough" | "travel" | "event");
                    TalismanPatternDto {
                        pattern_id: key.to_owned(),
                        name: t.name.clone(),
                        element: t.element.clone(),
                        tier,
                        known,
                        is_phu_bao: is_pb,
                        is_scaled,
                        min_level,
                        max_tier,
                        is_combat_slottable,
                        draw_odds_pct: None,
                        ink_cost_lt: None,
                        ink_fail_refund_lt: None,
                        v_mat_req: None,
                        min_rarity: None,
                        yield_base: None,
                        expected_yield: None,
                        xp_success: None,
                        xp_fail: None,
                    }
                })
                .collect()
        })
        .unwrap_or_default();
    // Synthesize Phù Bảo pattern entry from `crafting_talismans.config["phu_bao"]` (`RC505-P1-38`).
    if let Some(data) = gd
        && !patterns.iter().any(|p| p.is_phu_bao)
        && let Some(pb_cfg) = data
            .crafting_talismans
            .config
            .get("phu_bao")
            .and_then(DataVal::as_map)
    {
        let min_tier = pb_cfg
            .get("min_realm")
            .and_then(DataVal::as_i64)
            .unwrap_or(2)
            .max(0) as u32;
        let known = person.is_some_and(|p| {
            p.realm_index >= i64::from(min_tier)
                || p.known_talisman_patterns
                    .iter()
                    .any(|v| v.as_str().is_some_and(|s| s.contains("phu_bao")))
        });
        patterns.push(TalismanPatternDto {
            pattern_id: "phu_bao".to_owned(),
            name: "Phù Bảo (Treasure Talisman)".to_owned(),
            element: String::new(),
            tier: min_tier,
            known,
            is_phu_bao: true,
            is_scaled: false,
            min_level: 0,
            max_tier: 4,
            is_combat_slottable: false,
            draw_odds_pct: None,
            ink_cost_lt: None,
            ink_fail_refund_lt: None,
            v_mat_req: None,
            min_rarity: None,
            yield_base: None,
            expected_yield: None,
            xp_success: None,
            xp_fail: None,
        });
    }

    let talismans = if owner_key.is_empty() {
        Vec::new()
    } else {
        let extras = person.map(|p| &p.extras);
        let slotted_pb_id = person
            .and_then(|p| p.slotted_phu_bao.as_ref())
            .and_then(|v| {
                v.as_str()
                    .or_else(|| v.get("item_id").and_then(Value::as_str))
            })
            .filter(|s| !s.is_empty());
        let slotted_arr = person
            .and_then(|p| p.slotted_talismans.as_ref())
            .and_then(Value::as_array);
        db.items_by_owner(&owner_key)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| {
                is_item_not_lost_or_destroyed(it)
                    && (it
                        .kind
                        .as_deref()
                        .is_some_and(|k| k.contains("talisman") || k.contains("phu"))
                        || it.is_phu_bao == Some(true))
            })
            .map(|it| {
                let is_pb = it.is_phu_bao == Some(true);
                let (slotted, slot_index) = if is_pb {
                    if slotted_pb_id == Some(it.id.as_str()) {
                        (true, Some(0))
                    } else {
                        (false, None)
                    }
                } else {
                    slotted_arr
                        .and_then(|arr| {
                            arr.iter().enumerate().find_map(|(idx, entry)| {
                                let matches_item = entry
                                    .get("item_id")
                                    .and_then(Value::as_str)
                                    .is_some_and(|eid| eid == it.id);
                                let matches_tpl = entry
                                    .get("item_id")
                                    .and_then(Value::as_str)
                                    .is_none_or(str::is_empty)
                                    && item_template_id(it).is_some_and(|tid| {
                                        entry.as_str() == Some(tid)
                                            || entry.get("template_id").and_then(Value::as_str)
                                                == Some(tid)
                                            || entry.get("template").and_then(Value::as_str)
                                                == Some(tid)
                                    });
                                (matches_item || matches_tpl).then(|| {
                                    entry
                                        .get("slot")
                                        .and_then(Value::as_u64)
                                        .map_or(idx as u32, |s| s as u32)
                                })
                            })
                        })
                        .map_or((false, None), |sidx| (true, Some(sidx)))
                };
                // Aggregate across all `utility_talisman_item:*` bindings; default `false`.
                let active = extras.is_some_and(|ex| {
                    ex.iter().any(|(k, v)| {
                        let Some(ctx) = k.strip_prefix("utility_talisman_item:") else {
                            return false;
                        };
                        v.as_str() == Some(it.id.as_str())
                            && ex
                                .get(&format!("utility_talisman:{ctx}"))
                                .and_then(Value::as_bool)
                                == Some(true)
                    })
                });
                let active_contexts: Vec<String> = person
                    .map(|p| {
                        p.extras
                            .iter()
                            .filter_map(|(k, v)| {
                                let ctx = k.strip_prefix("utility_talisman_item:")?;
                                (v.as_str() == Some(it.id.as_str())
                                    && p.extras
                                        .get(&format!("utility_talisman:{ctx}"))
                                        .and_then(Value::as_bool)
                                        == Some(true))
                                .then(|| ctx.to_owned())
                            })
                            .collect()
                    })
                    .unwrap_or_default();
                let use_kind = item_template_id(it)
                    .and_then(|tid| gd.and_then(|d| d.crafting_talismans.talismans.get_by_key(tid)))
                    .and_then(|tdef| tdef.fields.get("use").and_then(DataVal::as_str))
                    .unwrap_or(if is_pb { "phu_bao" } else { "unknown" })
                    .to_owned();
                let qty = it.qty.map_or(1_u32, |q| q.max(0.0).floor() as u32);
                let charges = if is_pb {
                    it.charges.unwrap_or(1.0)
                } else {
                    it.charges.unwrap_or_else(|| it.qty.unwrap_or(0.0))
                };
                TalismanItemDto {
                    item_id: it.id.clone(),
                    name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                    charges,
                    max_charges: it.max_charges.unwrap_or(1.0),
                    is_phu_bao: is_pb,
                    active,
                    guard_rule: it
                        .default_guard
                        .as_ref()
                        .and_then(Value::as_str)
                        .map(str::to_owned),
                    use_kind,
                    active_contexts,
                    template_id: item_template_id(it).map(str::to_owned),
                    slotted,
                    slot_index,
                    reserved: it.reserved.unwrap_or(false),
                    consigned: it.consigned.unwrap_or(false),
                    qty,
                    tier: it.tier.unwrap_or(0).max(0) as u32,
                }
            })
            .collect()
    };

    let active_sealing_job_paused = person
        .and_then(|p| {
            p.sealing_job
                .as_ref()
                .and_then(|v| v.get("paused"))
                .and_then(Value::as_bool)
                .or_else(|| {
                    let mj = p.extras.get("multi_job")?;
                    (json_str(Some(mj), "kind").as_deref() == Some("seal_phu_bao"))
                        .then(|| mj.get("paused").and_then(Value::as_bool))?
                })
        })
        .unwrap_or(false);

    let tal_skill_key = gd
        .and_then(|d| {
            d.crafting_talismans
                .config
                .get("skill")
                .and_then(DataVal::as_str)
        })
        .unwrap_or("phu_luc");
    let (crafter_skill_level, crafter_skill_xp) = person
        .and_then(|p| p.skills.as_ref())
        .and_then(|m| m.get(tal_skill_key))
        .map_or((0, 0.0), |s| (s.level as i32, s.xp));
    let altar_level = pid.map_or(0, |id| home_work_eff_level(db, id, "talisman_altar")) as i32;
    let realm_idx = person.map_or(0, |p| p.realm_index.clamp(0, 4) as usize);
    let pouch_cap = gd
        .and_then(|d| {
            d.crafting_talismans
                .config
                .get("pouch_slots_by_realm")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(realm_idx))
                .and_then(DataVal::as_i64)
        })
        .map_or((2 + realm_idx).min(6) as u32, |v| v.max(1) as u32);
    let sealable_arts = collect_sealable_arts(person, gd);
    let (venue_quote, phu_bao_quotes, draw_base_odds_pct, focus_yield_pct) = if let Some(data) = gd
    {
        let (vq, pbq, odds, foc) = super::quotes::build_talisman_quotes(
            &super::quotes::TalismanQuoteCtx {
                session,
                db,
                gd: data,
                pid,
                person,
                sealable_arts: &sealable_arts,
                graphs,
            },
            &mut patterns,
        );
        (Some(vq), pbq, odds, foc)
    } else {
        let odds = (50.0 + f64::from(crafter_skill_level) * 5.0 + f64::from(altar_level) * 4.0)
            .clamp(10.0, 95.0);
        let spent = person
            .and_then(|p| p.season_time_used)
            .unwrap_or(session.season_time_used);
        (
            None,
            Vec::new(),
            odds,
            ((1.0 - spent).clamp(0.0, 1.0)) * 100.0,
        )
    };

    TalismanDetailView {
        player_id: pid.map(|id| id.to_string()),
        sealing_exhaustion_seasons: person.map_or(0, |p| p.sealing_exhaustion_seasons as i32),
        active_sealing_job: person.and_then(|p| {
            p.sealing_job
                .as_ref()
                .and_then(|v| {
                    json_str(Some(v), "pattern_id").or_else(|| json_str(Some(v), "art_id"))
                })
                .or_else(|| {
                    let mj = p.extras.get("multi_job")?;
                    (json_str(Some(mj), "kind").as_deref() == Some("seal_phu_bao")).then(|| {
                        json_str(Some(mj), "pattern_id")
                            .or_else(|| json_str(Some(mj), "art_id"))
                            .or_else(|| json_str(Some(mj), "kind"))
                    })?
                })
        }),
        // Match default `true` in `fight_compile_talismans.rs` and v1 (`RC505-P1-38`).
        phu_bao_blind_auto_arm: person
            .and_then(|p| p.extras.get("phu_bao_blind_auto_arm"))
            .and_then(Value::as_bool)
            .unwrap_or(true),
        phu_bao_safety_latch: person
            .and_then(|p| p.extras.get("phu_bao_safety_latch"))
            .and_then(Value::as_bool)
            .unwrap_or(true),
        patterns,
        talismans,
        active_sealing_job_paused,
        sealable_arts,
        player_realm_index: person.map_or(0, |p| p.realm_index as i32),
        crafter_skill_level,
        crafter_skill_xp,
        altar_level,
        pouch_cap,
        draw_base_odds_pct,
        focus_yield_pct,
        venue_quote,
        phu_bao_quotes,
    }
}
