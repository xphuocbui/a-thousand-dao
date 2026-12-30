//! Live workshop view builders (`RefiningDetailView` and `TalismanDetailView`)
//! split from `craft_abode.rs` to keep every file `<= 780` LOC.

#[path = "craft_abode_quotes.rs"]
mod quotes;
#[path = "craft_abode_talisman.rs"]
mod talisman;

pub use talisman::{build_talisman_detail, build_talisman_detail_with_graphs};

use serde_json::Value;
use sim_api::{RefiningDetailView, RefiningItemDto, RefiningRecipeDto, SealableArtDto};
use sim_core::{PersonId, PlaceId, gmath};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::{effective_talent, linh_can::LinhCan};
use sim_rules::crafting::alchemy::{
    AlchemyCraftGdInput, KilnTerms, all_recipes_from_gd, plan_craft_gd,
};
use sim_rules::crafting::refinery::{
    OP_CUSTOM, OP_NAMED, RefineRequest, grade_power_mults_from_gd, recipe_quote_gd,
    tier_value_scales_from_gd,
};
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use super::super::character::build_full_character_sheet_with_graphs;
use super::super::fight::fight_compile::CompileGraphs;
use super::super::{
    equipped_slot_map, is_item_not_lost_or_destroyed, item_card_template_id, json_str, len_u32,
    resolve_person_id,
};

const FORGEABLE_VARIANTS: &[&str] = &["loi", "am", "hon_don", "bang", "quang", "phong"];

/// Effective home work level matching `actions/refining_quotes.rs::home_work_eff_level` (`RC16-5C-01`).
pub(super) fn home_work_eff_level(db: &WorldDb, pid: PersonId, work_id: &str) -> i64 {
    let Some(p) = db.people.get(pid) else {
        return 0;
    };
    let Some(home) = p
        .home_id
        .as_deref()
        .filter(|h| !h.is_empty() && p.location_id.as_deref() == Some(*h))
    else {
        return 0;
    };
    let Some(qi) = parse_prefixed_id::<PlaceId>("l", home)
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref())
    else {
        return 0;
    };
    let pid_str = pid.to_string();
    if sim_world::provinces::is_layer1_work_dormant(
        Some(qi),
        &pid_str,
        p.extras.get("dormant_works"),
        work_id,
    ) {
        return 0;
    }
    qi.get("layer1")
        .and_then(|l1| l1.get(&pid_str))
        .and_then(|m| m.get(work_id))
        .filter(|e| e.get("left").and_then(Value::as_bool) != Some(true))
        .and_then(|e| e.get("level").and_then(Value::as_i64))
        .unwrap_or(0)
        .max(0)
}

/// Known combat arts (unlocked technique abilities) that pass `is_sealable_art` (`IC-W15-M4-02`,
/// `RC16-5C-14`: honors legacy `td.level` and template-only `td.def == None` techniques).
pub(super) fn collect_sealable_arts(
    person: Option<&sim_data::PersonRecord>,
    gd: Option<&GameData>,
) -> Vec<SealableArtDto> {
    let (Some(p), Some(data)) = (person, gd) else {
        return Vec::new();
    };
    crate::actions::refining::collect_known_art_ids(p, data)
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
) -> (KilnTerms, bool, f64, f64) {
    let loc_id = person.and_then(|p| p.location_id.as_deref()).unwrap_or("");
    // IC-W19-DANLO (`RC19-5C-01`): any standing `dan_lo` (Stages 1..3) passing partial-stage F5
    // access returns `active: true` with `fee = compute_gp_use_fee(...)` and `craft_divider_pts`,
    // matching `actions/refining_quotes.rs` and oracle `great_projects_perks.gd:278-323,1049-1114`.
    // Only Stage-3 completion perks (`fuel_mult_gp`, `alchemy_rho_bonus`, `grade_heat_bonus`,
    // `unbound_raw_bonus`) gate on `is_gp_complete_active(rec)`.
    let gp = (!loc_id.is_empty())
        .then(|| {
            db.great_projects.get(loc_id).filter(|rec| {
                if rec.kind != "dan_lo" || sim_world::provinces::effective_stage(rec) < 1 {
                    return false;
                }
                pid.is_none_or(|actor_id| {
                    if sim_world::provinces::is_gp_complete_active(rec) {
                        sim_world::provinces::check_gp_access(db, rec, actor_id).is_ok()
                    } else {
                        let mut finished = (*rec).clone();
                        finished.stage = i64::from(i32::MAX);
                        finished.damaged_stage = 0;
                        finished.standing_state = "intact".to_owned();
                        sim_world::provinces::check_gp_access(db, &finished, actor_id).is_ok()
                    }
                })
            })
        })
        .flatten();
    let Some(rec) = gp else {
        return (KilnTerms::default(), false, 0.0, 0.0);
    };
    let eff_stage_i =
        sim_world::provinces::effective_stage(rec).min(rec.stage - rec.damaged_stage.max(0));
    if eff_stage_i <= 0 {
        return (KilnTerms::default(), false, 0.0, 0.0);
    }
    let eff_stage = eff_stage_i as f64;
    let r_eff = rec.refinement.max(0) as f64;
    let eff_n = 1.0 + r_eff;
    let kind_def = gd.great_projects.kinds.get_by_key("dan_lo");
    let per_stage = kind_def.and_then(|kd| kd.fields.get("per_stage").and_then(DataVal::as_map));
    let seat_div = per_stage
        .and_then(|ps| ps.get("seat_craft_divider").and_then(DataVal::as_f64))
        .unwrap_or(4.0);
    let div_pts = seat_div * (eff_stage + gmath::ln(1.0 + r_eff));
    let complete = sim_world::provinces::is_gp_complete_active(rec);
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
    let (fuel_mult_gp, alchemy_rho_bonus, grade_heat_bonus, unbound_raw_bonus) = if complete {
        let perk = kind_def.and_then(|kd| kd.perk.as_map());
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
        (
            fuel_mult_gp,
            a_cap("alchemy_rho_m", 0.05, "alchemy_rho_c", 0.5),
            a_cap("grade_heat_m", 0.08, "grade_heat_c", 0.5),
            a_cap("unbound_fuel_cut_m", 0.12, "unbound_fuel_cut_c", 0.5),
        )
    } else {
        (1.0, 0.0, 0.0, 0.0)
    };
    (
        KilnTerms {
            active: true,
            fee,
            fuel_mult_gp,
            craft_divider_pts: div_pts,
            alchemy_rho_bonus,
        },
        complete,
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

    let eq_ids: Vec<String> = person
        .map(|p| equipped_slot_map(p).values().cloned().collect())
        .unwrap_or_default();
    let items: Vec<RefiningItemDto> = if owner_key.is_empty() {
        Vec::new()
    } else {
        db.items_by_owner(&owner_key)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| {
                it.kind.as_deref() == Some("artifact") && is_item_not_lost_or_destroyed(it)
            })
            .map(|it| {
                let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
                let is_unique = it.unique == Some(true)
                    || it.named.as_deref().is_some_and(|nk| {
                        gd.and_then(|d| d.named_items.get_by_key(nk))
                            .is_some_and(|ni| ni.unique)
                    });
                let is_zero_stat = it.attack.unwrap_or(0.0).abs() <= 1e-9
                    && it.defense.unwrap_or(0.0).abs() <= 1e-9;
                RefiningItemDto {
                    item_id: it.id.clone(),
                    name: it.name.clone().unwrap_or_else(|| it.id.clone()),
                    // Canonical 0-based tier (`RC505-P1-38`).
                    tier: it.tier.unwrap_or(0) as i32,
                    grade: it.grade.unwrap_or(0) as i32,
                    is_natal: person.and_then(|p| p.natal_item_id.as_deref())
                        == Some(it.id.as_str()),
                    template_id: item_card_template_id(it).map(str::to_owned),
                    affix_count: match it.affixes.as_ref() {
                        Some(Value::Array(a)) => len_u32(a.len()),
                        Some(Value::Object(m)) => len_u32(m.len()),
                        _ => 0,
                    },
                    equipped: eq_ids.iter().any(|eid| eid == &it.id),
                    is_named,
                    is_unique,
                    is_zero_stat,
                }
            })
            .take(80)
            .collect()
    };

    let mut recipes = Vec::new();
    let purse_lt = db.ledger.balance(&Holder::Player).max(0.0) as i64;
    let furnace_lv = pid.map_or(0, |id| home_work_eff_level(db, id, "earth_fire_furnace"));
    let mut crafter_skill_level = 0_i32;
    let mut crafter_skill_xp = 0.0_f64;
    let mut crafter_alchemy_level = person
        .and_then(|p| p.skills.as_ref())
        .and_then(|s| s.get("dan_dao"))
        .map_or(0, |e| e.level as i32);
    let mut kiln_active = false;
    let mut kiln_fee_lt = 0.0_f64;
    let mut refining_success_stat = 0.0_f64;
    let mut refining_grade_chance = 0.0_f64;
    let mut venue_quote = None;
    let mut forge_tier_quotes = Vec::new();
    let dual_furnace_unlocked =
        person.is_some_and(|p| sim_rules::dao::person_capabilities(p).contains(&10));
    let qualified_variant_elems: Vec<String> = person
        .map(|p| {
            let lc = LinhCan::from_person(p);
            FORGEABLE_VARIANTS
                .iter()
                .filter(|v| lc.has(v))
                .map(|v| (*v).to_owned())
                .collect()
        })
        .unwrap_or_default();
    if let Some(data) = gd {
        let dan_lv = person
            .and_then(|p| p.skills.as_ref())
            .and_then(|s| s.get("dan_dao"))
            .map_or(0, |e| e.level);
        crafter_alchemy_level = dan_lv as i32;
        let refine_skill = data
            .crafting_refining
            .config
            .get("skill")
            .and_then(DataVal::as_str)
            .unwrap_or("luyen_khi");
        let (khi_lv, khi_xp) = person
            .and_then(|p| p.skills.as_ref())
            .and_then(|s| s.get(refine_skill))
            .map_or((0, 0.0), |e| (e.level, e.xp));
        crafter_skill_level = khi_lv as i32;
        crafter_skill_xp = khi_xp;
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
        let (
            hoa_p,
            kim_p,
            thuy_p,
            ngo_tinh,
            alch_stat,
            ref_stat,
            grade_stat,
            alch_yield,
            sheet_opt,
        ) = if let Some(p) = person {
            let lc = LinhCan::from_person(p);
            let sh = build_full_character_sheet_with_graphs(p, db, data, &owned_all, graphs);
            let ngo = effective_talent(data, p, &sh, "ngo_tinh");
            let alch_s = sh.total("alchemy_success");
            let ref_s = sh.total("refining_success");
            let grd_s = sh.total("refine_grade_chance");
            let alch_y = sh.total("alchemy_yield").max(0.0) as u32;
            (
                lc.purity("hoa"),
                lc.purity("kim"),
                lc.purity("thuy"),
                ngo,
                alch_s,
                ref_s,
                grd_s,
                alch_y,
                Some(sh),
            )
        } else {
            (0.0, 0.0, 0.0, 50.0, 0.0, 0.0, 0.0, 0, None)
        };
        refining_success_stat = ref_stat;
        refining_grade_chance = grade_stat;
        let (kiln_terms, kiln_complete, gp_grade_heat_bonus, gp_unbound_raw_bonus) =
            resolve_local_kiln_terms(pid, person, db, data);
        kiln_active = kiln_terms.active;
        kiln_fee_lt = kiln_terms.fee as f64;
        let (vq, tq) = quotes::build_refining_venue_and_tier_quotes(&quotes::RefiningQuoteCtx {
            db,
            gd: data,
            session,
            person,
            sheet: sheet_opt.as_ref(),
            kiln_terms,
            kiln_complete,
            gp_grade_heat_bonus,
            gp_unbound_raw_bonus,
            furnace_lv,
            khi_lv,
            khi_xp,
            kim_p,
            hoa_p,
            thuy_p,
            ngo_tinh,
            ref_stat,
            grade_stat,
            purse_lt,
        });
        let has_forge_scarred = vq.has_forge_scarred;
        venue_quote = Some(vq);
        forge_tier_quotes = tq;
        let alch_fail_frac = data
            .items_recipes
            .alchemy
            .get("fail_xp_fraction")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.5);
        let max_brews = if dual_furnace_unlocked { 2_u32 } else { 1_u32 };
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
            // RC16-5C-01: restore `+ 1` stretch-brew window matching `economy_craft.rs:83-85`
            // and `alchemy.rs:83, 330` so Lv.0 alchemists can brew Lv.1 starter pills.
            let known = dan_lv + 1 >= rec.min_level
                || known_rec.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(&rec.id)));
            let ready = quotes::alchemy_recipe_ingredients_ready(db, data, &owner_key, &rec);
            let xp_ok = data
                .items_recipes
                .recipes
                .get_by_key(&rec.id)
                .map_or(10.0, |r| r.xp.max(1.0));
            recipes.push(RefiningRecipeDto {
                recipe_id: rec.id,
                name: rec.name,
                category: "alchemy".to_owned(),
                tier: rec.tier.max(1),
                kiln_fee_lt: (plan.fuel_lt + plan.fee_lt) as f64,
                success_rate: (plan.breakdown.total / 100.0).clamp(0.0, 1.0),
                known,
                min_skill_level: Some(rec.min_level as i32),
                max_brews_per_season: Some(max_brews),
                ingredients_ready: Some(ready),
                fuel_lt: Some(plan.fuel_lt as f64),
                gp_fee_lt: Some(plan.fee_lt as f64),
                xp_success: Some(xp_ok),
                xp_fail: Some(xp_ok * alch_fail_frac),
                v_mat_req: None,
                min_rarity: None,
            });
        }
        let tier_scales = tier_value_scales_from_gd(data);
        let grade_mults = grade_power_mults_from_gd(data);
        let ref_fail_frac = data
            .crafting_refining
            .config
            .get("fail_xp_fraction")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.5);
        let ref_xp0 = data
            .crafting_refining
            .config
            .get("xp_base")
            .and_then(DataVal::as_list)
            .and_then(|l| l.first())
            .and_then(DataVal::as_f64)
            .unwrap_or(40.0);
        let v_mat_t0 =
            sim_rules::crafting::refinery::required_v_struct(data, 0, OP_CUSTOM, 0) as f64;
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
                furnace_level_eff: furnace_lv,
                refining_success: ref_stat,
                refine_grade_chance: grade_stat,
                forge_scarred: has_forge_scarred,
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
            let (odds_bd, quote) = recipe_quote_gd(data, &req);
            recipes.push(RefiningRecipeDto {
                recipe_id: bid.to_owned(),
                name,
                category: "forge".to_owned(),
                // Uniform 1-based `1..=5` wire tier (`IC-14`).
                tier: 1,
                kiln_fee_lt: quote.total_lt as f64,
                success_rate: (odds_bd.total / 100.0).clamp(0.0, 1.0),
                known: true,
                min_skill_level: Some(0),
                max_brews_per_season: None,
                ingredients_ready: None,
                fuel_lt: Some(quote.fuel as f64),
                gp_fee_lt: Some(quote.gp_fee as f64),
                xp_success: Some(ref_xp0),
                xp_fail: Some(ref_xp0 * ref_fail_frac),
                v_mat_req: Some(v_mat_t0),
                min_rarity: Some(1),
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
                bound: true,
                skill_level: khi_lv,
                hoa_purity: hoa_p,
                kim_purity: kim_p,
                ngo_tinh,
                furnace_level_eff: furnace_lv,
                refining_success: ref_stat,
                refine_grade_chance: grade_stat,
                forge_scarred: has_forge_scarred,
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
            let (odds_bd, quote) = recipe_quote_gd(data, &req);
            let v_mat =
                sim_rules::crafting::refinery::required_v_struct(data, tier, OP_NAMED, g_idx)
                    as f64;
            let min_r = data
                .crafting_refining
                .config
                .get("min_rarity")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(tier))
                .and_then(DataVal::as_i64)
                .unwrap_or((tier as i64 + 1).min(4)) as i32;
            let min_lv =
                sim_rules::crafting::refinery::required_min_level(data, tier, OP_NAMED, g_idx)
                    as i32;
            let xp_base = data
                .crafting_refining
                .config
                .get("xp_base")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(tier))
                .and_then(DataVal::as_f64)
                .unwrap_or(40.0);
            let xp_mult = data
                .crafting_refining
                .config
                .get("op_xp_mult")
                .and_then(DataVal::as_map)
                .and_then(|m| m.get(OP_NAMED))
                .and_then(DataVal::as_f64)
                .unwrap_or(1.5);
            recipes.push(RefiningRecipeDto {
                recipe_id: key.to_owned(),
                name: ni.name.clone(),
                category: "named_forge".to_owned(),
                // Uniform 1-based `1..=5` wire tier (`IC-14`).
                tier: (tier + 1) as u32,
                kiln_fee_lt: quote.total_lt as f64,
                success_rate: (odds_bd.total / 100.0).clamp(0.0, 1.0),
                known,
                min_skill_level: Some(min_lv),
                max_brews_per_season: None,
                ingredients_ready: None,
                fuel_lt: Some(quote.fuel as f64),
                gp_fee_lt: Some(quote.gp_fee as f64),
                xp_success: Some(xp_base * xp_mult),
                xp_fail: Some(xp_base * xp_mult * ref_fail_frac),
                v_mat_req: Some(v_mat),
                min_rarity: Some(min_r),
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
        qualified_variant_elems,
        crafter_skill_level,
        crafter_skill_xp,
        crafter_alchemy_level,
        furnace_level: furnace_lv as i32,
        kiln_active,
        kiln_fee_lt,
        refining_success_stat,
        refining_grade_chance,
        dual_furnace_unlocked,
        dual_furnace_available: Some(dual_furnace_unlocked),
        max_brews: Some(if dual_furnace_unlocked { 2 } else { 1 }),
        venue_quote,
        forge_tier_quotes,
    }
}
