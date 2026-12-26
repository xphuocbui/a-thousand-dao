//! Live workshop view builders (`RefiningDetailView` and `TalismanDetailView`)
//! split from `craft_abode.rs` to keep every file `<= 780` LOC.

use serde_json::Value;
use sim_api::{
    RefiningDetailView, RefiningItemDto, RefiningRecipeDto, SealableArtDto, TalismanDetailView,
    TalismanItemDto, TalismanPatternDto,
};
use sim_core::{PersonId, gmath};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::{effective_talent, linh_can::LinhCan};
use sim_rules::crafting::alchemy::{
    AlchemyCraftGdInput, KilnTerms, all_recipes_from_gd, plan_craft_gd,
};
use sim_rules::crafting::refinery::{
    OP_CUSTOM, OP_NAMED, RefineRequest, compute_fuel, grade_power_mults_from_gd,
    success_chance as refine_chance, tier_value_scales_from_gd,
};
use sim_state::{Holder, SessionState, WorldDb};

use super::super::character::build_full_character_sheet_with_graphs;
use super::super::fight::fight_compile::CompileGraphs;
use super::super::{
    is_item_not_lost_or_destroyed, item_template_id, json_str, len_u32, resolve_person_id,
};

/// Known combat arts (unlocked technique abilities) that pass `is_sealable_art` (`IC-W15-M4-02`).
fn collect_sealable_arts(
    person: Option<&sim_data::PersonRecord>,
    gd: Option<&GameData>,
) -> Vec<SealableArtDto> {
    let (Some(p), Some(data)) = (person, gd) else {
        return Vec::new();
    };
    let mut known: Vec<String> = Vec::new();
    for (_, td) in p.techniques.iter() {
        let layer = td.layer.unwrap_or(1);
        let Some(def) = td.def.as_deref() else {
            continue;
        };
        for ab in &def.abilities {
            if !ab.ability_id.is_empty()
                && layer >= ab.unlock_layer.round() as i64
                && !known.iter().any(|x| x == &ab.ability_id)
            {
                known.push(ab.ability_id.clone());
            }
        }
    }
    known.sort();
    known
        .into_iter()
        .filter_map(|aid| {
            let def = data.combat_arts.get_by_key(&aid)?;
            sim_rules::crafting::talismans::is_sealable_art(def).ok()?;
            let name = if def.name.is_empty() {
                aid.clone()
            } else {
                def.name.clone()
            };
            Some(SealableArtDto { id: aid, name })
        })
        .collect()
}

fn resolve_local_kiln_terms(
    pid: Option<PersonId>,
    person: Option<&sim_data::PersonRecord>,
    db: &WorldDb,
    gd: &GameData,
) -> (KilnTerms, f64, f64) {
    let loc_id = person.and_then(|p| p.location_id.as_deref()).unwrap_or("");
    let gp = (!loc_id.is_empty())
        .then(|| {
            db.great_projects.get(loc_id).filter(|rec| {
                rec.kind == "dan_lo"
                    && sim_world::provinces::is_gp_complete_active(rec)
                    && pid.is_none_or(|actor_id| {
                        sim_world::provinces::check_gp_access(db, rec, actor_id).is_ok()
                    })
            })
        })
        .flatten();
    let Some(rec) = gp else {
        return (KilnTerms::default(), 0.0, 0.0);
    };
    let eff_stage_i = sim_world::provinces::effective_stage(rec);
    if eff_stage_i <= 0 {
        return (KilnTerms::default(), 0.0, 0.0);
    }
    let eff_stage = eff_stage_i as f64;
    let r_eff = rec.refinement.max(0) as f64;
    let eff_n = 1.0 + r_eff;
    let kind_def = gd.great_projects.kinds.get_by_key("dan_lo");
    let fee = pid.map_or_else(
        || {
            rec.extras
                .get("use_fee")
                .and_then(Value::as_i64)
                .or_else(|| {
                    kind_def
                        .and_then(|kd| kd.fields.get("fee_base").and_then(DataVal::as_f64))
                        .map(|f| f.round() as i64)
                })
                .unwrap_or(20)
                .max(0)
        },
        |actor_id| sim_world::provinces::compute_gp_use_fee(db, Some(gd), rec, actor_id).max(0),
    );
    let perk = kind_def.and_then(|kd| kd.perk.as_map());
    let per_stage = kind_def.and_then(|kd| kd.fields.get("per_stage").and_then(DataVal::as_map));
    let fuel_floor = perk
        .and_then(|p| p.get("fuel_floor").and_then(DataVal::as_f64))
        .unwrap_or(0.70)
        .clamp(0.1, 1.0);
    let fuel_c = perk
        .and_then(|p| p.get("fuel_c").and_then(DataVal::as_f64))
        .unwrap_or(0.25)
        .max(0.0);
    let fuel_mult_gp = rec
        .extras
        .get("fuel_mult")
        .and_then(Value::as_f64)
        .unwrap_or_else(|| fuel_floor + (1.0 - fuel_floor) / (1.0 + fuel_c * eff_n))
        .clamp(fuel_floor, 1.0);
    let seat_div = per_stage
        .and_then(|ps| ps.get("seat_craft_divider").and_then(DataVal::as_f64))
        .unwrap_or(4.0);
    let div_pts = seat_div * (eff_stage + gmath::ln(1.0 + r_eff));
    let a_cap = |m_key: &str, m_def: f64, c_key: &str, c_def: f64| -> f64 {
        let m = perk
            .and_then(|p| p.get(m_key).and_then(DataVal::as_f64))
            .unwrap_or(m_def);
        let c = perk
            .and_then(|p| p.get(c_key).and_then(DataVal::as_f64))
            .unwrap_or(c_def);
        let z = c * eff_n;
        if m <= 0.0 || z <= 0.0 {
            0.0
        } else {
            m * z / (1.0 + z)
        }
    };
    let alchemy_rho_bonus = a_cap("alchemy_rho_m", 0.05, "alchemy_rho_c", 0.5);
    let grade_heat_bonus = a_cap("grade_heat_m", 0.08, "grade_heat_c", 0.5);
    let unbound_raw_bonus = a_cap("unbound_fuel_cut_m", 0.12, "unbound_fuel_cut_c", 0.5);
    (
        KilnTerms {
            active: true,
            fee,
            fuel_mult_gp,
            craft_divider_pts: div_pts,
            alchemy_rho_bonus,
        },
        grade_heat_bonus,
        unbound_raw_bonus,
    )
}

/// Builds live [`RefiningDetailView`] from player inventory and `GameData`.
#[must_use]
pub fn build_refining_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> RefiningDetailView {
    build_refining_detail_with_graphs(session, db, gd, CompileGraphs::default())
}

/// Builds live [`RefiningDetailView`] reusing cached Dao/Mastery/Way graphs and live local
/// `dan_lo` `KilnTerms` (`RC505-P1-38`, `RC505-P2-13`).
#[must_use]
pub fn build_refining_detail_with_graphs(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    graphs: CompileGraphs<'_>,
) -> RefiningDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let owner_key = pid.map(|id| id.to_string()).unwrap_or_default();

    let items: Vec<RefiningItemDto> = if owner_key.is_empty() {
        Vec::new()
    } else {
        db.items_by_owner(&owner_key)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| {
                it.kind.as_deref() == Some("artifact") && is_item_not_lost_or_destroyed(it)
            })
            .map(|it| RefiningItemDto {
                item_id: it.id.clone(),
                name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                // Canonical 0-based tier (`RC505-P1-38`).
                tier: it.tier.unwrap_or(0) as i32,
                grade: it.grade.unwrap_or(0) as i32,
                is_natal: person.and_then(|p| p.natal_item_id.as_deref()) == Some(it.id.as_str()),
                template_id: item_template_id(it).map(str::to_owned),
                affix_count: match it.affixes.as_ref() {
                    Some(Value::Array(a)) => len_u32(a.len()),
                    Some(Value::Object(m)) => len_u32(m.len()),
                    _ => 0,
                },
            })
            .take(80)
            .collect()
    };

    let mut recipes = Vec::new();
    let purse_lt = db.ledger.balance(&Holder::Player).max(0.0) as i64;
    if let Some(data) = gd {
        let dan_lv = person
            .and_then(|p| p.skills.as_ref())
            .and_then(|s| s.get("dan_dao"))
            .map_or(0, |e| e.level);
        let refine_skill = data
            .crafting_refining
            .config
            .get("skill")
            .and_then(DataVal::as_str)
            .unwrap_or("luyen_khi");
        let khi_lv = person
            .and_then(|p| p.skills.as_ref())
            .and_then(|s| s.get(refine_skill))
            .map_or(0, |e| e.level);
        let owned_all: Vec<ItemRecord> = if owner_key.is_empty() {
            Vec::new()
        } else {
            db.items_by_owner(&owner_key)
                .iter()
                .filter_map(|&iid| db.items.get(iid))
                .filter(|it| is_item_not_lost_or_destroyed(it))
                .cloned()
                .collect()
        };
        let (hoa_p, kim_p, ngo_tinh, alch_stat, ref_stat, alch_yield) = if let Some(p) = person {
            let lc = LinhCan::from_person(p);
            let sh = build_full_character_sheet_with_graphs(p, db, data, &owned_all, graphs);
            (
                lc.purity("hoa"),
                lc.purity("kim"),
                effective_talent(data, p, &sh, "ngo_tinh"),
                sh.total("alchemy_success"),
                sh.total("refining_success"),
                sh.total("alchemy_yield").max(0.0) as u32,
            )
        } else {
            (0.0, 0.0, 50.0, 0.0, 0.0, 0)
        };
        let (kiln_terms, gp_grade_heat_bonus, gp_unbound_raw_bonus) =
            resolve_local_kiln_terms(pid, person, db, data);
        let known_rec = person
            .and_then(|p| p.extras.get("known_recipes"))
            .and_then(Value::as_array);
        for rec in all_recipes_from_gd(data) {
            let plan = plan_craft_gd(
                data,
                &AlchemyCraftGdInput {
                    recipe_id: &rec.id,
                    skill_level: dan_lv,
                    hoa_purity: hoa_p,
                    ngo_tinh,
                    alchemy_success_stat: alch_stat,
                    alchemy_yield_bonus: alch_yield,
                    purse_lt,
                    kiln: kiln_terms,
                },
            );
            let known = dan_lv >= rec.min_level
                || known_rec.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(&rec.id)));
            recipes.push(RefiningRecipeDto {
                recipe_id: rec.id,
                name: rec.name,
                category: "alchemy".to_owned(),
                tier: rec.tier.max(1),
                kiln_fee_lt: plan.fuel_lt as f64,
                success_rate: (plan.breakdown.total / 100.0).clamp(0.0, 1.0),
                known,
            });
        }
        let tier_scales = tier_value_scales_from_gd(data);
        let grade_mults = grade_power_mults_from_gd(data);
        for base in &data.items_artifacts.bases {
            let Some(bid) = base.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            let name = base
                .get("name")
                .and_then(DataVal::as_str)
                .unwrap_or(bid)
                .to_owned();
            let base_val = base
                .get("base_value")
                .or_else(|| base.get("value"))
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0);
            let req = RefineRequest {
                op: OP_CUSTOM.to_owned(),
                base_id: bid.to_owned(),
                base_value: base_val,
                tier: 0,
                grade: 0,
                skill_level: khi_lv,
                hoa_purity: hoa_p,
                kim_purity: kim_p,
                ngo_tinh,
                refining_success: ref_stat,
                purse_lt,
                gp_active: kiln_terms.active,
                gp_fee: kiln_terms.fee,
                gp_fuel_mult: kiln_terms.fuel_mult_gp,
                gp_grade_heat_bonus,
                gp_unbound_raw_bonus,
                gp_craft_divider_pts: kiln_terms.craft_divider_pts,
                tier_value_scales: tier_scales,
                grade_power_mults: grade_mults,
                ..RefineRequest::default()
            };
            recipes.push(RefiningRecipeDto {
                recipe_id: bid.to_owned(),
                name,
                category: "forge".to_owned(),
                // Uniform 1-based `1..=5` wire tier (`IC-14`).
                tier: 1,
                kiln_fee_lt: compute_fuel(data, &req, 1.0) as f64,
                success_rate: (refine_chance(data, &req).total / 100.0).clamp(0.0, 1.0),
                known: true,
            });
        }
        let rarity_offset = data
            .items_artifacts
            .named
            .get("rarity_offset")
            .and_then(DataVal::as_i64)
            .unwrap_or(1);
        let unique_rarity_min = data
            .items_artifacts
            .named
            .get("unique_rarity_min")
            .and_then(DataVal::as_i64)
            .unwrap_or(5);
        for (_, key, ni) in data.named_items.iter() {
            // Exclude explicit uniques, Grade-4 implicit uniques (`grade + rarity_offset >= unique_rarity_min`),
            // and non-craftable drop-only items (`IC-14`).
            let is_implicit_unique = (i64::from(ni.grade) + rarity_offset) >= unique_rarity_min;
            let craftable = !ni.unique
                && !is_implicit_unique
                && (ni.sources.is_empty()
                    || ni.sources.iter().any(|s| s.as_str() == Some("craft")));
            if !craftable {
                continue;
            }
            let known =
                person.is_some_and(|p| p.known_blueprints.iter().any(|v| v.as_str() == Some(key)));
            let g_idx = ni.grade.min(4) as usize;
            let base_val = data
                .items_artifacts
                .bases
                .iter()
                .find(|b| b.get("id").and_then(DataVal::as_str) == Some(ni.base.as_str()))
                .and_then(|b| {
                    b.get("base_value")
                        .or_else(|| b.get("value"))
                        .and_then(DataVal::as_f64)
                })
                .unwrap_or(100.0);
            let tier = data
                .crafting_refining
                .config
                .get("blueprint_min_tier")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(g_idx))
                .and_then(DataVal::as_i64)
                .map_or(g_idx.min(4), |t| t.clamp(0, 4) as usize);
            let req = RefineRequest {
                op: OP_NAMED.to_owned(),
                base_id: ni.base.clone(),
                base_value: base_val,
                tier,
                grade: g_idx,
                skill_level: khi_lv,
                hoa_purity: hoa_p,
                kim_purity: kim_p,
                ngo_tinh,
                refining_success: ref_stat,
                purse_lt,
                gp_active: kiln_terms.active,
                gp_fee: kiln_terms.fee,
                gp_fuel_mult: kiln_terms.fuel_mult_gp,
                gp_grade_heat_bonus,
                gp_unbound_raw_bonus,
                gp_craft_divider_pts: kiln_terms.craft_divider_pts,
                tier_value_scales: tier_scales,
                grade_power_mults: grade_mults,
                ..RefineRequest::default()
            };
            recipes.push(RefiningRecipeDto {
                recipe_id: key.to_owned(),
                name: ni.name.clone(),
                category: "named_forge".to_owned(),
                // Uniform 1-based `1..=5` wire tier (`IC-14`).
                tier: (tier + 1) as u32,
                kiln_fee_lt: compute_fuel(data, &req, 1.0) as f64,
                success_rate: (refine_chance(data, &req).total / 100.0).clamp(0.0, 1.0),
                known,
            });
        }
    }

    // Fall back to `p.sealing_job` when `extras["multi_job"]` is absent (`RC505-P1-38`).
    let multi_job = person.and_then(|p| p.extras.get("multi_job"));
    let active_multi_job = multi_job
        .and_then(|v| json_str(Some(v), "kind"))
        .or_else(|| {
            person
                .and_then(|p| p.sealing_job.as_ref())
                .filter(|v| v.as_object().is_some_and(|m| !m.is_empty()))
                .map(|_| "seal_phu_bao".to_owned())
        });
    let multi_step_index = multi_job
        .and_then(|v| v.get("step"))
        .and_then(Value::as_u64)
        .or_else(|| {
            person
                .and_then(|p| p.sealing_job.as_ref())
                .and_then(|v| v.get("step").or_else(|| v.get("done")))
                .and_then(Value::as_u64)
        })
        .unwrap_or(0) as u32;
    let active_multi_job_paused = multi_job
        .and_then(|v| v.get("paused"))
        .and_then(Value::as_bool)
        .or_else(|| {
            person
                .and_then(|p| p.sealing_job.as_ref())
                .and_then(|v| v.get("paused"))
                .and_then(Value::as_bool)
        })
        .unwrap_or(false);
    RefiningDetailView {
        player_id: pid.map(|id| id.to_string()),
        player_balance: db.ledger.balance(&Holder::Player),
        active_multi_job,
        multi_step_index,
        known_blueprint_count: person.map_or(0, |p| len_u32(p.known_blueprints.len())),
        recipes,
        items,
        active_multi_job_paused,
        sealable_arts: collect_sealable_arts(person, gd),
    }
}

/// Builds live [`TalismanDetailView`] from player talisman items and `GameData`.
#[must_use]
pub fn build_talisman_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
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
                    TalismanPatternDto {
                        pattern_id: key.to_owned(),
                        name: t.name.clone(),
                        element: t.element.clone(),
                        tier,
                        known,
                        is_phu_bao: is_pb,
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
                    .unwrap_or(if is_pb { "phu_bao" } else { "combat" })
                    .to_owned();
                let qty = it.qty.map_or(1_u32, |q| q.max(0.0).floor() as u32);
                TalismanItemDto {
                    item_id: it.id.clone(),
                    name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                    charges: it.charges.unwrap_or(1.0),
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

    TalismanDetailView {
        player_id: pid.map(|id| id.to_string()),
        sealing_exhaustion_seasons: person.map_or(0, |p| p.sealing_exhaustion_seasons as i32),
        active_sealing_job: person.and_then(|p| {
            p.sealing_job
                .as_ref()
                .and_then(|v| json_str(Some(v), "pattern_id"))
                .or_else(|| {
                    let mj = p.extras.get("multi_job")?;
                    (json_str(Some(mj), "kind").as_deref() == Some("seal_phu_bao")).then(|| {
                        json_str(Some(mj), "pattern_id").or_else(|| json_str(Some(mj), "kind"))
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
        sealable_arts: collect_sealable_arts(person, gd),
    }
}
