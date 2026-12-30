//! Abode works & 12 formations catalog builder split from `views/craft_abode.rs` (`T-046`).

use serde_json::{Map, Value};
use sim_api::AbodeWorkDto;
use sim_core::gmath;
use sim_data::{DataVal, GameData, PersonRecord, PlaceRecord};

/// Output of building all layer-1 abode works + all 12 abode formations.
pub(super) struct AbodeWorksSummary {
    pub(super) works: Vec<AbodeWorkDto>,
    pub(super) highest_next_lv: i64,
}

fn dormant_val_contains(val: Option<&Value>, wid: &str) -> bool {
    let base = sim_world::provinces::abode_land::work_base_id(wid);
    let matches = |s: &str| {
        let bare = s
            .strip_prefix("w:")
            .or_else(|| s.strip_prefix("f:"))
            .unwrap_or(s);
        s == wid || bare == wid || sim_world::provinces::abode_land::work_base_id(bare) == base
    };
    match val {
        Some(Value::Array(arr)) => arr.iter().filter_map(Value::as_str).any(matches),
        Some(Value::Object(m)) => m
            .iter()
            .any(|(k, v)| v.as_bool() == Some(true) && matches(k)),
        _ => false,
    }
}

/// Canonical fallback layer-1 abode work row (`map_works.json`) when `GameData` is unloaded.
struct FallbackWork {
    id: &'static str,
    name: &'static str,
    category: &'static str,
    base_cost: f64,
    growth: f64,
    mat_per_lv: i64,
    mat_rarity: i64,
    seasons_per_lv: i64,
    upkeep_per_lv: f64,
}

const FALLBACK_LAYER1_WORKS: [FallbackWork; 6] = [
    FallbackWork {
        id: "tended_abode",
        name: "Dưỡng động phủ",
        category: "permanent",
        base_cost: 300.0,
        growth: 2.0,
        mat_per_lv: 1,
        mat_rarity: 2,
        seasons_per_lv: 1,
        upkeep_per_lv: 0.0,
    },
    FallbackWork {
        id: "private_spring",
        name: "Linh tuyền",
        category: "permanent",
        base_cost: 300.0,
        growth: 2.0,
        mat_per_lv: 1,
        mat_rarity: 2,
        seasons_per_lv: 1,
        upkeep_per_lv: 0.0,
    },
    FallbackWork {
        id: "focus_array",
        name: "Tụ nguyên trận",
        category: "upkept",
        base_cost: 200.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        seasons_per_lv: 0,
        upkeep_per_lv: 3.0,
    },
    FallbackWork {
        id: "earth_fire_furnace",
        name: "Địa Hỏa Lò",
        category: "upkept",
        base_cost: 200.0,
        growth: 2.8,
        mat_per_lv: 1,
        mat_rarity: 2,
        seasons_per_lv: 0,
        upkeep_per_lv: 3.0,
    },
    FallbackWork {
        id: "talisman_altar",
        name: "Phù Án",
        category: "upkept",
        base_cost: 150.0,
        growth: 2.7,
        mat_per_lv: 1,
        mat_rarity: 2,
        seasons_per_lv: 0,
        upkeep_per_lv: 2.0,
    },
    FallbackWork {
        id: "beast_pen",
        name: "Linh Thú Viên",
        category: "upkept",
        base_cost: 250.0,
        growth: 2.4,
        mat_per_lv: 1,
        mat_rarity: 2,
        seasons_per_lv: 0,
        upkeep_per_lv: 4.0,
    },
];

/// Canonical fallback abode formation row (`crafting_formations.json`) when `GameData` is unloaded.
struct FallbackFormation {
    id: &'static str,
    name: &'static str,
    base_cost: f64,
    growth: f64,
    mat_per_lv: i64,
    mat_rarity: i64,
    upkeep_per_lv: f64,
}

const FALLBACK_FORMATIONS: [FallbackFormation; 12] = [
    FallbackFormation {
        id: "tu_linh",
        name: "Tụ Linh Trận",
        base_cost: 150.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        upkeep_per_lv: 10.0,
    },
    FallbackFormation {
        id: "thanh_moc",
        name: "Thanh Mộc Trận",
        base_cost: 120.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 1,
        upkeep_per_lv: 8.0,
    },
    FallbackFormation {
        id: "ho_son",
        name: "Hộ Sơn Trận",
        base_cost: 100.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 1,
        upkeep_per_lv: 6.0,
    },
    FallbackFormation {
        id: "dia_hoa_dan",
        name: "Địa Hỏa Tụ Đan Trận",
        base_cost: 160.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        upkeep_per_lv: 12.0,
    },
    FallbackFormation {
        id: "linh_cham_bao",
        name: "Linh Châm Luyện Bảo Trận",
        base_cost: 180.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        upkeep_per_lv: 12.0,
    },
    FallbackFormation {
        id: "thanh_mac_phu",
        name: "Thanh Mặc Phù Án Trận",
        base_cost: 140.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 1,
        upkeep_per_lv: 10.0,
    },
    FallbackFormation {
        id: "tinh_tam_tran",
        name: "Tĩnh Tâm Ngưng Thần Trận",
        base_cost: 170.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        upkeep_per_lv: 11.0,
    },
    FallbackFormation {
        id: "thanh_tuyen_tran",
        name: "Thanh Tuyền Tẩy Độc Trận",
        base_cost: 190.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        upkeep_per_lv: 12.0,
    },
    FallbackFormation {
        id: "an_vu_tran",
        name: "Ẩn Vụ Mê Tung Trận",
        base_cost: 150.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        upkeep_per_lv: 9.0,
    },
    FallbackFormation {
        id: "ngu_thu_vien",
        name: "Ngự Thú Linh Uẩn Trận",
        base_cost: 210.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 2,
        upkeep_per_lv: 14.0,
    },
    FallbackFormation {
        id: "dan_van_tran",
        name: "Đan Vận Hồi Nguyên Trận",
        base_cost: 240.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 3,
        upkeep_per_lv: 16.0,
    },
    FallbackFormation {
        id: "ngu_hanh_dinh",
        name: "Ngũ Hành Định Mạch Trận",
        base_cost: 220.0,
        growth: 2.5,
        mat_per_lv: 1,
        mat_rarity: 3,
        upkeep_per_lv: 15.0,
    },
];

/// Builds all 6 layer-1 abode works + all 12 abode formations with uncapped `g + 2` / `2x`
/// scaling metadata and upfront material/upkeep/season costs (`T-046`).
pub(super) fn build_abode_works_and_formations(
    person: Option<&PersonRecord>,
    place: Option<&PlaceRecord>,
    gd: Option<&GameData>,
    eff_grade: i64,
) -> AbodeWorksSummary {
    let built_works = person
        .and_then(|p| p.extras.get("abode_works"))
        .and_then(Value::as_array);
    let work_levels = person
        .and_then(|p| p.extras.get("abode_work_levels"))
        .and_then(Value::as_object);
    let layer1_rec: Option<&Map<String, Value>> = person.and_then(|p| {
        place
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("layer1"))
            .and_then(|l1| l1.get(&p.id))
            .and_then(Value::as_object)
    });
    let layer1_level_of = |wid: &str| -> i64 {
        let Some(rec) = layer1_rec else {
            return 0;
        };
        rec.get("works")
            .and_then(|w| w.get(wid))
            .or_else(|| rec.get(wid))
            .and_then(|v| {
                v.as_i64()
                    .or_else(|| v.get("level").and_then(Value::as_i64))
                    .or_else(|| v.as_bool().map(i64::from))
            })
            .unwrap_or(0)
    };
    let has_work = |id: &str| {
        layer1_level_of(id) > 0
            || built_works.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(id)))
    };
    let work_savings = person
        .and_then(|p| {
            p.extras
                .get("abode_work_savings")
                .or_else(|| p.extras.get("works_saving"))
        })
        .and_then(Value::as_object);
    let saved_lt_of = |wid: &str| -> f64 {
        let from_extra = work_savings
            .and_then(|m| m.get(wid))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let from_l1 = layer1_rec
            .and_then(|rec| {
                rec.get("works")
                    .and_then(|w| w.get(wid))
                    .or_else(|| rec.get(wid))
            })
            .and_then(|v| {
                v.get("saved_lt")
                    .or_else(|| v.get("saving"))
                    .and_then(Value::as_f64)
            })
            .unwrap_or(0.0);
        from_extra.max(from_l1).max(0.0)
    };
    let abode_dormant = place
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("dormant"));
    let res_dormant = person.and_then(|p| {
        place
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("residences"))
            .and_then(|r| r.get(&p.id))
            .and_then(|r| r.get("dormant"))
    });
    let extra_dormant = person.and_then(|p| p.extras.get("dormant_works"));
    let is_work_dormant = |wid: &str| -> bool {
        dormant_val_contains(abode_dormant, wid)
            || dormant_val_contains(res_dormant, wid)
            || dormant_val_contains(extra_dormant, wid)
            || layer1_rec
                .and_then(|rec| {
                    rec.get("works")
                        .and_then(|w| w.get(wid))
                        .or_else(|| rec.get(wid))
                })
                .and_then(|v| v.get("dormant"))
                .and_then(Value::as_bool)
                == Some(true)
    };

    let free_lv = sim_world::provinces::cave_abode::free_level(eff_grade);
    let mut highest_next_lv = 1_i64;
    let mut works: Vec<AbodeWorkDto> = if let Some(data) = gd
        && !data.map_works.works.is_empty()
    {
        data.map_works
            .works
            .iter()
            .filter(|(_, wval)| wval.get("layer").and_then(DataVal::as_i64) == Some(1))
            .map(|(wid, wval)| {
                let name = wval
                    .get("name")
                    .and_then(DataVal::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(wid)
                    .to_owned();
                let category = wval
                    .get("category")
                    .or_else(|| wval.get("kind"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("work")
                    .to_owned();
                let cur_lv = work_levels
                    .and_then(|m| m.get(wid))
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    .max(layer1_level_of(wid));
                let next_lv = cur_lv + 1;
                highest_next_lv = highest_next_lv.max(next_lv);
                let base_cost = sim_world::provinces::cave_abode::work_cost_lt(data, wid, next_lv)
                    .unwrap_or(300.0 * (eff_grade as f64));
                let mult = sim_world::provinces::cave_abode::price_mult(eff_grade, next_lv);
                let cost_lt = gmath::round(base_cost * mult);
                let mats = (wval
                    .get("materials_per_level")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0)
                    * next_lv)
                    .max(0) as u32;
                let mat_rar = wval
                    .get("rarity_min")
                    .or_else(|| wval.get("material_rarity"))
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0)
                    .max(0) as i32;
                let upkeep_per = wval
                    .get("upkeep")
                    .or_else(|| wval.get("upkeep_lt"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0)
                    .max(0.0);
                let seasons_per = wval
                    .get("seasons_per_level")
                    .or_else(|| wval.get("seasons"))
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0)
                    .max(0);
                let seasons_needed = if seasons_per > 0 {
                    (seasons_per * next_lv).max(1) as u32
                } else {
                    1
                };
                AbodeWorkDto {
                    work_id: wid.clone(),
                    name,
                    category,
                    built: cur_lv > 0 || has_work(wid),
                    cost_lt,
                    saved_lt: saved_lt_of(wid),
                    level: cur_lv as i32,
                    max_level: 0,
                    dormant: is_work_dormant(wid),
                    base_cost_lt: base_cost,
                    free_level: free_lv as i32,
                    surcharge_mult: mult,
                    materials_needed: mats,
                    material_min_rarity: mat_rar,
                    upkeep_lt: gmath::round(upkeep_per * (next_lv as f64)),
                    seasons_needed,
                    uncapped: true,
                }
            })
            .collect()
    } else {
        FALLBACK_LAYER1_WORKS
            .iter()
            .map(|fw| {
                let cur_lv = work_levels
                    .and_then(|m| m.get(fw.id))
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    .max(layer1_level_of(fw.id));
                let next_lv = cur_lv + 1;
                highest_next_lv = highest_next_lv.max(next_lv);
                let base_cost =
                    gmath::round(fw.base_cost * gmath::pow(fw.growth, (next_lv - 1) as f64));
                let mult = sim_world::provinces::cave_abode::price_mult(eff_grade, next_lv);
                let seasons_needed = if fw.seasons_per_lv > 0 {
                    (fw.seasons_per_lv * next_lv).max(1) as u32
                } else {
                    1
                };
                AbodeWorkDto {
                    work_id: fw.id.to_owned(),
                    name: fw.name.to_owned(),
                    category: fw.category.to_owned(),
                    built: cur_lv > 0 || has_work(fw.id),
                    cost_lt: gmath::round(base_cost * mult),
                    saved_lt: saved_lt_of(fw.id),
                    level: cur_lv as i32,
                    max_level: 0,
                    dormant: is_work_dormant(fw.id),
                    base_cost_lt: base_cost,
                    free_level: free_lv as i32,
                    surcharge_mult: mult,
                    materials_needed: (fw.mat_per_lv * next_lv).max(0) as u32,
                    material_min_rarity: fw.mat_rarity.max(0) as i32,
                    upkeep_lt: gmath::round(fw.upkeep_per_lv * (next_lv as f64)),
                    seasons_needed,
                    uncapped: true,
                }
            })
            .collect()
    };

    let form_map = person
        .and_then(|p| p.formations.as_ref())
        .and_then(Value::as_object);
    let form_skill_key = gd
        .and_then(|d| d.crafting_formations.config.get("skill"))
        .and_then(DataVal::as_str)
        .unwrap_or("tran_phap");
    let form_skill_lv = person
        .and_then(|p| p.skills.as_ref())
        .and_then(|m| m.get(form_skill_key))
        .map_or(0, |s| s.level);
    let form_cap15 = if person.is_some_and(|p| sim_rules::dao::person_capabilities(p).contains(&15))
    {
        gd.map_or(2_i64, |data| {
            (sim_rules::dao::capability_param_f64(data, 15, "extra_levels", 2.0).round() as i64)
                .max(1)
        })
    } else {
        0
    };
    let formation_max_level = sim_rules::crafting::formations::max_level(form_skill_lv, form_cap15);

    if let Some(data) = gd
        && !data.crafting_formations.formations.is_empty()
    {
        for (_, fid, fdef) in data.crafting_formations.formations.iter() {
            let cur_lv = form_map
                .and_then(|m| m.get(fid))
                .and_then(|v| {
                    v.as_i64()
                        .or_else(|| v.get("level").and_then(Value::as_i64))
                })
                .unwrap_or(0);
            let next_lv = cur_lv + 1;
            highest_next_lv = highest_next_lv.max(next_lv);
            let base = fdef
                .fields
                .get("cost_lt")
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0);
            let growth = fdef
                .fields
                .get("cost_growth")
                .and_then(DataVal::as_f64)
                .unwrap_or(2.5);
            let def_mult = fdef
                .fields
                .get("price_mult")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
                .max(0.0);
            let base_cost =
                gmath::round(base * def_mult * gmath::pow(growth, cur_lv.max(0) as f64));
            let abode_mult = sim_world::provinces::cave_abode::price_mult(eff_grade, next_lv);
            let cost_lt = gmath::round(
                base * def_mult * abode_mult * gmath::pow(growth, cur_lv.max(0) as f64),
            );
            let mat_need = (fdef
                .fields
                .get("materials_per_level")
                .and_then(DataVal::as_i64)
                .unwrap_or(0)
                * next_lv)
                .max(0) as u32;
            let mat_rar = fdef
                .fields
                .get("material_rarity")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(0) as i32;
            let upkeep_per = fdef
                .fields
                .get("upkeep_lt_per_level")
                .or_else(|| fdef.fields.get("upkeep_lt"))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0)
                .max(0.0);
            let seasons_needed = fdef
                .fields
                .get("season_cost")
                .and_then(DataVal::as_f64)
                .map_or(1_u32, |s| (s.ceil() as u32).max(1));
            let form_dormant = is_work_dormant(fid)
                || form_map
                    .and_then(|m| m.get(fid))
                    .and_then(|v| v.get("dormant"))
                    .and_then(Value::as_bool)
                    == Some(true);
            works.push(AbodeWorkDto {
                work_id: fid.to_owned(),
                name: fdef.name.clone(),
                category: "formation".to_owned(),
                built: cur_lv > 0,
                cost_lt,
                saved_lt: saved_lt_of(fid),
                level: cur_lv as i32,
                max_level: formation_max_level as i32,
                dormant: form_dormant,
                base_cost_lt: base_cost,
                free_level: free_lv as i32,
                surcharge_mult: abode_mult,
                materials_needed: mat_need,
                material_min_rarity: mat_rar,
                upkeep_lt: gmath::snappedf((upkeep_per * (next_lv as f64)) / 4.0, 0.01),
                seasons_needed,
                uncapped: true,
            });
        }
    } else {
        for ff in &FALLBACK_FORMATIONS {
            let cur_lv = form_map
                .and_then(|m| m.get(ff.id))
                .and_then(|v| {
                    v.as_i64()
                        .or_else(|| v.get("level").and_then(Value::as_i64))
                })
                .unwrap_or(0);
            let next_lv = cur_lv + 1;
            highest_next_lv = highest_next_lv.max(next_lv);
            let base_cost =
                gmath::round(ff.base_cost * gmath::pow(ff.growth, cur_lv.max(0) as f64));
            let abode_mult = sim_world::provinces::cave_abode::price_mult(eff_grade, next_lv);
            let cost_lt = gmath::round(
                ff.base_cost * abode_mult * gmath::pow(ff.growth, cur_lv.max(0) as f64),
            );
            let form_dormant = is_work_dormant(ff.id)
                || form_map
                    .and_then(|m| m.get(ff.id))
                    .and_then(|v| v.get("dormant"))
                    .and_then(Value::as_bool)
                    == Some(true);
            works.push(AbodeWorkDto {
                work_id: ff.id.to_owned(),
                name: ff.name.to_owned(),
                category: "formation".to_owned(),
                built: cur_lv > 0,
                cost_lt,
                saved_lt: saved_lt_of(ff.id),
                level: cur_lv as i32,
                max_level: formation_max_level as i32,
                dormant: form_dormant,
                base_cost_lt: base_cost,
                free_level: free_lv as i32,
                surcharge_mult: abode_mult,
                materials_needed: (ff.mat_per_lv * next_lv).max(0) as u32,
                material_min_rarity: ff.mat_rarity.max(0) as i32,
                upkeep_lt: gmath::snappedf((ff.upkeep_per_lv * (next_lv as f64)) / 4.0, 0.01),
                seasons_needed: 1,
                uncapped: true,
            });
        }
    }

    AbodeWorksSummary {
        works,
        highest_next_lv,
    }
}
