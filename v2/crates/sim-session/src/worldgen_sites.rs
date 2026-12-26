//! Place climate, sect starting-dial, and land-weighted spirit-root helpers extracted from
//! `worldgen_topo.rs` so both modules stay `<= 780` LOC (land products: `worldgen_land.rs`).

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, OrdMap, PlaceId, ProvinceId};
use sim_data::{DataVal, GameData};
use sim_rules::dao::{RootState, VariantMeta};
use sim_state::WorldDb;

pub(super) fn starting_dials_for_sect(gd: &GameData, sect_key: &str) -> Value {
    let arch = gd.sects_members.sect_archetypes.get(&sect_key.to_owned());
    let mut obj = Map::new();
    for k in [
        "tax",
        "expansion",
        "openness",
        "war_readiness",
        "recruitment",
    ] {
        let v = arch
            .and_then(|a| gd.sects_members.archetype_dials.get(a))
            .and_then(|m| m.get(&k.to_owned()).copied())
            .unwrap_or(2);
        obj.insert(k.to_owned(), json!(v));
    }
    Value::Object(obj)
}

/// Derives `(temp_c, rain_mm)` for a place from explicit metadata or its region's climate mean
/// adjusted by elevation lapse rate (`-6.5 C/km`).
pub(crate) fn derive_place_climate(
    gd: &GameData,
    region_id: u32,
    elevation_km: f32,
    extra: &OrdMap<String, DataVal>,
) -> (f64, f64) {
    let reg = gd
        .regions
        .iter()
        .find_map(|(_, _, r)| (r.id == region_id).then_some(r));
    let t_raw = extra
        .get("temp_c")
        .and_then(DataVal::as_f64)
        .or_else(|| reg.map(|r| r.mean_temp_c - f64::from(elevation_km.max(0.0)) * 6.5))
        .unwrap_or(18.0);
    let r_raw = extra
        .get("rain_mm")
        .and_then(DataVal::as_f64)
        .or_else(|| reg.map(|r| r.mean_rain_mm))
        .unwrap_or(800.0);
    let temp_c = (t_raw * 10.0).round() / 10.0;
    let rain_mm = r_raw.max(0.0).round();
    (temp_c.clamp(-10.0, 40.0), rain_mm.clamp(0.0, 1600.0))
}

/// Rolls an ordinary/stand-in NPC spiritual root with innate & derived variants matching
/// `LinhCan.roll` (`linh_can.gd:154-348`, `RC14-5B-08`, `RC14-5B-26`).
pub(crate) fn roll_npc_linh_can_with_variants(
    gd: &GameData,
    db: &WorldDb,
    loc_id: Option<&str>,
    rng: &mut GodotPcg32,
) -> Value {
    let cfg = gd.character_attributes.sections.get("linh_can");
    let cfg_f = |k: &str, fb: f64| cfg.and_then(|c| c.get(k)?.as_f64()).unwrap_or(fb);
    let p_mean = cfg_f("purity_mean", 50.0) as f32;
    let p_sd = cfg_f("purity_sd", 20.0) as f32;
    let p_min = cfg_f("purity_min", 10.0);
    let p_max = cfg_f("purity_max", 100.0);
    let void_max = cfg
        .and_then(|c| c.get("void_max_elements")?.as_i64())
        .unwrap_or(2) as usize;
    let conv_f = cfg_f("convergence_factor", 0.6);
    let trans_f = cfg_f("transmutation_factor", 0.12);
    let chaos_f = cfg_f("chaos_factor", 5.0);
    let shift = cfg_f("land_purity_shift", 6.0);
    let land_k = cfg_f("land_k", 1.0);
    let lf_min = cfg_f("land_factor_min", 0.25);
    let lf_max = cfg_f("land_factor_max", 3.0);
    let var_land_k = cfg_f("variant_land_k", 1.0);
    let var_land_max = cfg_f("variant_land_max", 5.0);

    let land_qi = loc_id
        .and_then(|s| sim_state::parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.province_id.as_deref())
        .and_then(|ps| sim_state::parse_prefixed_id::<ProvinceId>("v", ps))
        .and_then(|prid| db.provinces.get(prid))
        .and_then(|pr| pr.extras.get("land_qi"))
        .and_then(Value::as_object);
    let cycle: [&str; 5] = ["moc", "hoa", "tho", "kim", "thuy"];
    let mut factors = [1.0_f64; 5];
    let mut even_land = true;
    if let Some(lq) = land_qi {
        for (i, el) in cycle.iter().enumerate() {
            let v = lq.get(*el).and_then(Value::as_f64).unwrap_or(0.0);
            let mean = gd
                .land_element_means
                .get(&(*el).to_owned())
                .copied()
                .unwrap_or(0.0);
            if v > 0.0 && mean > 0.0 {
                let f = sim_core::gmath::pow(v / mean, land_k).clamp(lf_min, lf_max);
                factors[i] = f;
                if (f - 1.0).abs() > 1e-4 {
                    even_land = false;
                }
            }
        }
    }
    let count_weights = [
        cfg.and_then(|c| c.get("count_weights")?.get("1")?.as_f64())
            .unwrap_or(45.0),
        cfg.and_then(|c| c.get("count_weights")?.get("2")?.as_f64())
            .unwrap_or(32.0),
        cfg.and_then(|c| c.get("count_weights")?.get("3")?.as_f64())
            .unwrap_or(15.0),
        cfg.and_then(|c| c.get("count_weights")?.get("4")?.as_f64())
            .unwrap_or(6.5),
        cfg.and_then(|c| c.get("count_weights")?.get("5")?.as_f64())
            .unwrap_or(1.5),
    ];
    let tot_cw: f64 = count_weights.iter().sum();
    let mut cw_roll = f64::from(rng.randf()) * tot_cw.max(1.0);
    let mut count = 1usize;
    for (i, w) in count_weights.iter().enumerate() {
        cw_roll -= *w;
        if cw_roll <= 0.0 {
            count = i + 1;
            break;
        }
    }
    let mut idxs = [0usize, 1, 2, 3, 4];
    for i in 0..count {
        let pick = if even_land {
            i + (rng.rand_bounded((5 - i) as u32) as usize)
        } else {
            let tw: f64 = idxs[i..].iter().map(|&k| factors[k]).sum();
            let mut r = f64::from(rng.randf()) * tw.max(1e-6);
            let mut chosen = 4;
            for (pos, &k) in idxs.iter().enumerate().skip(i) {
                r -= factors[k];
                if r <= 0.0 {
                    chosen = pos;
                    break;
                }
            }
            chosen
        };
        idxs.swap(i, pick);
    }
    let mut root = RootState::default();
    for &k in &idxs[..count] {
        let mut raw = f64::from(rng.randfn(p_mean, p_sd));
        if !even_land {
            raw += shift * (factors[k] - 1.0);
        }
        root.elements
            .insert(cycle[k].to_owned(), raw.round().clamp(p_min, p_max));
    }
    let var_boost = |vid: &str| -> f64 {
        let Some(lq) = land_qi else { return 1.0 };
        let v = lq.get(vid).and_then(Value::as_f64).unwrap_or(0.0);
        if v <= 0.0 {
            return 1.0;
        }
        (1.0 + v * var_land_k).clamp(1.0, var_land_max)
    };
    let innate_cfg = cfg.and_then(|c| c.get("innate_chance"));
    for vd in &gd.character_elements.variants {
        let Some(vid) = vd.get("id").and_then(DataVal::as_str) else {
            continue;
        };
        let origin = vd.get("origin").and_then(DataVal::as_str).unwrap_or("");
        if origin == "innate" {
            if vid == "hu_khong" && root.elements.len() > void_max {
                continue;
            }
            let base_p = innate_cfg
                .and_then(|m| m.get(vid)?.as_f64())
                .unwrap_or(match vid {
                    "phong" => 0.025,
                    "huyet" => 0.015,
                    "hu_khong" => 0.005,
                    _ => 0.0,
                });
            let p = (base_p * var_boost(vid)).min(1.0);
            if p > 0.0 && f64::from(rng.randf()) < p {
                let pur = f64::from(rng.randfn(p_mean, p_sd))
                    .round()
                    .clamp(p_min, p_max);
                root.variants.insert(vid.to_owned(), pur);
            }
        } else {
            let reqs: Vec<&str> = vd
                .get("requires")
                .and_then(DataVal::as_list)
                .map(|l| l.iter().filter_map(DataVal::as_str).collect())
                .unwrap_or_default();
            if reqs.is_empty()
                || !reqs
                    .iter()
                    .all(|e| root.elements.contains_key(&(*e).to_owned()))
            {
                continue;
            }
            let factor = if origin == "convergence" {
                if reqs.len() > 2 { chaos_f } else { conv_f }
            } else {
                trans_f
            };
            let mut p = factor;
            for e in &reqs {
                p *= root.purity(e) / 100.0;
            }
            let p = (p.min(1.0) * var_boost(vid)).min(1.0);
            if f64::from(rng.randf()) < p {
                root.variants.insert(vid.to_owned(), 1.0);
            }
        }
    }
    if !root.variants.is_empty() {
        let meta = VariantMeta::from_game_data(gd);
        root.recompute_derived(&meta);
    }
    let els: Map<String, Value> = root
        .elements
        .iter()
        .map(|(k, &v)| (k.clone(), json!(v)))
        .collect();
    let vars: Map<String, Value> = root
        .variants
        .iter()
        .map(|(k, &v)| (k.clone(), json!(v)))
        .collect();
    json!({"elements": Value::Object(els), "variants": Value::Object(vars), "road": {}})
}
