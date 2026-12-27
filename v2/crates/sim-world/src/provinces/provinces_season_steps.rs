//! Seasonal province building countdowns, site growth, layer-2 projection, GP herb selection,
//! and market regional access sync.
//!
//! Extracted from `provinces_season.rs` (`Wave 13` LOC split + `RC6-03-P2-08` / `RC6-03-P2-17`).

use std::sync::OnceLock;

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PlaceId, ProvinceId, fnv1a_64_str, gmath};
use sim_data::{DataVal, GameData, ProvinceRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use super::buildings::{
    building_config, has_unpaid_building, province_site_values, visit_buildings,
};
use super::great_projects::{STANDING_INTACT, cached_kind_spec_ref, effective_stage, h_red};
use super::map_production::map_production_config;
use super::provinces_events::{effective_building_level, is_ruined, is_unpaid_upkept};

static PROD_WORK_GAINS_CACHE: OnceLock<OrdMap<String, f64>> = OnceLock::new();

fn default_prod_work_gains() -> OrdMap<String, f64> {
    let mut m = OrdMap::new();
    m.insert("vein_dressing".to_owned(), 0.03);
    m.insert("worked_mine".to_owned(), 0.10);
    m
}

/// Seeds cached `map_works` production-stat `per_level` gains from [`GameData`].
pub(super) fn init_prod_work_gains_from_gd(gd: &GameData) {
    if gd.map_works.works.is_empty() {
        return;
    }
    let mut m = OrdMap::new();
    for (wid, dv) in gd.map_works.works.iter() {
        if dv.get("stat").and_then(DataVal::as_str) == Some("production")
            && let Some(per) = dv.get("per_level").and_then(DataVal::as_f64)
            && per > 0.0
        {
            m.insert(wid.clone(), per);
        }
    }
    if !m.is_empty() {
        let _ = PROD_WORK_GAINS_CACHE.set(m);
    }
}

/// Computes `MapWorks.production_gain(gd, qi)` from `qi["layer2"]` (`map_works.gd:142-148`).
fn layer2_production_gain(qi: &Value) -> f64 {
    static FALLBACK: OnceLock<OrdMap<String, f64>> = OnceLock::new();
    let gains = PROD_WORK_GAINS_CACHE
        .get()
        .unwrap_or_else(|| FALLBACK.get_or_init(default_prod_work_gains));
    let Some(l2) = qi.get("layer2").and_then(Value::as_object) else {
        return 0.0;
    };
    let mut tot = 0.0_f64;
    for (id, entry) in l2 {
        let base_id = id.split(':').next().unwrap_or(id.as_str());
        if let Some(&per_lv) = gains.get(base_id) {
            let lv = entry.get("level").and_then(Value::as_f64).unwrap_or(0.0);
            if lv > 0.0 {
                tot += per_lv * lv;
            }
        }
    }
    tot
}

fn prov_bldg_proj_sig(prov: &ProvinceRecord) -> (bool, u64) {
    let mut rows: Vec<String> = Vec::new();
    visit_buildings(prov.buildings.as_ref(), |map_key, bkind, entry| {
        let st = entry
            .get("state")
            .and_then(Value::as_str)
            .unwrap_or("active");
        let lv = entry.get("level").and_then(Value::as_i64).unwrap_or(0);
        let unp = entry.get("unpaid").and_then(Value::as_i64).unwrap_or(0);
        let ruined = entry
            .get("ruined")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let elem = entry.get("element").and_then(Value::as_str).unwrap_or("");
        rows.push(format!("{map_key}|{bkind}|{st}|{lv}|{unp}|{ruined}|{elem}"));
    });
    if rows.is_empty() {
        return (false, 0);
    }
    rows.sort();
    (true, fnv1a_64_str(&rows.join(";")))
}

/// Per-province Great Project disaster shock multipliers `(raid_or_tide_mult, blight_mult)`.
#[derive(Debug, Default, Clone, Copy)]
pub(super) struct GpShockMults {
    pub raid_or_tide: f64,
    pub blight: f64,
}

/// Precomputes `GreatProjects::province_shock_mult` per province (`RC6-03-P1-06`).
pub(super) fn build_gp_shock_mults(db: &WorldDb, max_pid: usize) -> Vec<GpShockMults> {
    let mut out = vec![
        GpShockMults {
            raid_or_tide: 1.0,
            blight: 1.0,
        };
        max_pid
    ];
    if db.great_projects.is_empty() {
        return out;
    }
    let ho_spec = cached_kind_spec_ref("ho_thanh_dai_tran");
    let ho_max = ho_spec.map_or(5, |s| s.max_stages);
    let shock_c = ho_spec
        .and_then(|s| s.per_stage.get("shock_c").copied())
        .unwrap_or(0.25);

    let ld_spec = cached_kind_spec_ref("linh_dien");
    let ld_max = ld_spec.map_or(5, |s| s.max_stages);
    let blight_c = ld_spec
        .and_then(|s| s.perk.as_ref())
        .and_then(|dv| dv.get("blight_c"))
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(0.40);

    for (_, rec) in db.great_projects.iter() {
        let Some(pid) = parse_prefixed_id::<ProvinceId>("v", &rec.province_id) else {
            continue;
        };
        let pidx = pid.as_u32() as usize;
        if pidx >= out.len() {
            continue;
        }
        let s_eff = effective_stage(rec);
        if s_eff <= 0 {
            continue;
        }
        if rec.kind == "ho_thanh_dai_tran" {
            let r_eff = if rec.standing_state == STANDING_INTACT && s_eff >= ho_max {
                rec.refinement.max(0)
            } else {
                0
            };
            let energy = (s_eff as f64) + gmath::ln(1.0 + (r_eff as f64));
            let m = h_red(energy, shock_c);
            if m < out[pidx].raid_or_tide {
                out[pidx].raid_or_tide = m;
            }
        } else if rec.kind == "linh_dien"
            && rec.standing_state == STANDING_INTACT
            && s_eff >= ld_max
        {
            let energy = (1 + rec.refinement.max(0)) as f64;
            let m = h_red(energy, blight_c);
            if m < out[pidx].blight {
                out[pidx].blight = m;
            }
        }
    }
    out
}

/// Resolves the herb good ID credited for `linh_dien` Great Project `herb_out` (`RC6-03-P2-17`).
///
/// Mirrors `provinces_geo.gd:883-908`: picks the first local herb in `prov.places`, falling back
/// to the first herb in `GoodsCatalogue`, then `"ngung_khi_thao"`.
pub(super) fn gp_herb_good_for_province(db: &WorldDb, prov: &ProvinceRecord) -> String {
    for pl_s in &prov.places {
        let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", pl_s) else {
            continue;
        };
        let Some(pl) = db.places.get(pl_id) else {
            continue;
        };
        if let Some(local) = pl.local.as_ref() {
            for entry in &local.herbs {
                if !entry.herb.is_empty() {
                    return entry.herb.clone();
                }
            }
        }
    }
    if let Some(cat) = crate::economy::goods::goods_catalogue()
        && let Some(first_herb) = cat.class_good("herb1")
    {
        return first_herb.template_id.clone();
    }
    "ngung_khi_thao".to_owned()
}

/// Runs `ProvinceBuildings.season` across all provinces: decrements `"building"` `left` timers,
/// syncs unpaid/ruin states, grows `"minor"` sites, and projects live buildings onto `qi.layer2`
/// (`RC6-03-P2-08`, mirroring `province_buildings.gd:634-890`).
pub(super) fn advance_province_buildings_season(db: &mut WorldDb, prov_ids: &[ProvinceId]) {
    let bcfg = building_config();
    let ruin_n = bcfg.ruin_seasons.max(1);
    let mut dirty_provs: Vec<ProvinceId> = Vec::new();

    for &pid in prov_ids {
        let Some(prov) = db.provinces.get_mut(pid) else {
            continue;
        };
        let mut touched = false;
        if let Some(bval) = prov.buildings.as_mut() {
            let mut step_entry = |fallback_kind: &str, entry: &mut Value| {
                let Some(obj) = entry.as_object_mut() else {
                    return;
                };
                let bkind = obj
                    .get("kind")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(fallback_kind)
                    .to_owned();
                let def_opt = bcfg.kinds.get(&bkind);
                let is_live_upkept = def_opt.is_some_and(|d| d.live && d.kind == "upkept");
                let st = obj
                    .get("state")
                    .and_then(Value::as_str)
                    .unwrap_or("active")
                    .to_owned();
                if st == "building" {
                    let left_n = obj.get("left").and_then(Value::as_i64).unwrap_or(1) - 1;
                    obj.insert("left".to_owned(), json!(left_n.max(0)));
                    if left_n <= 0 {
                        let cur_lv = obj.get("level").and_then(Value::as_i64).unwrap_or(0);
                        let tgt = obj
                            .get("target")
                            .and_then(Value::as_i64)
                            .unwrap_or(cur_lv + 1)
                            .max(1);
                        obj.insert("level".to_owned(), json!(tgt));
                        obj.insert("state".to_owned(), Value::String("active".to_owned()));
                        obj.insert("unpaid".to_owned(), json!(0));
                        obj.insert("ruined".to_owned(), Value::Bool(false));
                        obj.remove("target");
                        touched = true;
                    }
                } else if matches!(st.as_str(), "active" | "unpaid") && is_live_upkept {
                    let unp = obj.get("unpaid").and_then(Value::as_i64).unwrap_or(0);
                    if st == "unpaid" || unp > 0 {
                        let new_st = if unp >= ruin_n {
                            "ruined"
                        } else if unp > 0 {
                            "unpaid"
                        } else {
                            "active"
                        };
                        if new_st != st {
                            obj.insert("state".to_owned(), Value::String(new_st.to_owned()));
                            obj.insert("ruined".to_owned(), Value::Bool(new_st == "ruined"));
                            touched = true;
                        }
                    }
                }
            };
            match bval {
                Value::Object(map) => {
                    for (k, v) in map.iter_mut() {
                        let k_str = k.clone();
                        step_entry(&k_str, v);
                    }
                }
                Value::Array(arr) => {
                    for v in arr.iter_mut() {
                        step_entry("", v);
                    }
                }
                _ => {}
            }
        }
        let (has_bldgs, cur_sig) = prov_bldg_proj_sig(prov);
        let prev_sig = prov.extras.get("bldg_proj_sig").and_then(Value::as_u64);
        if (has_bldgs || prev_sig.is_some()) && (touched || prev_sig != Some(cur_sig)) {
            prov.extras
                .insert("bldg_proj_sig".to_owned(), json!(cur_sig));
            dirty_provs.push(pid);
        }
    }

    for pid in dirty_provs {
        grow_minor_sites(db, pid);
        project_province_buildings(db, pid);
    }
}

/// Scales eligible `"minor"` sites up with matching live production building levels
/// (`province_buildings.gd:721-799`).
fn grow_minor_sites(db: &mut WorldDb, pid: ProvinceId) {
    let bcfg = building_config();
    let mp = map_production_config();
    let (places, levels_by_pk) = {
        let Some(prov) = db.provinces.get(pid) else {
            return;
        };
        let empty_sv = OrdMap::new();
        let owned_sv =
            has_unpaid_building(prov.buildings.as_ref()).then(|| province_site_values(db, prov));
        let sv_ref = owned_sv.as_ref().unwrap_or(&empty_sv);
        let mut levels: OrdMap<String, i64> = OrdMap::new();
        visit_buildings(prov.buildings.as_ref(), |_, bkind, entry| {
            let fallback_sites: &[&str] = match bkind {
                "mine_works" => &["mine"],
                "hunting_lodge" => &["beast_lair"],
                "spirit_fields" => &["spirit_vein", "hot_spring"],
                _ => &[],
            };
            let sites_owned: Vec<String> = if let Some(def) = bcfg.kinds.get(bkind) {
                if !def.live || def.sites.is_empty() {
                    return;
                }
                def.sites.clone()
            } else if bcfg.kinds.is_empty() && !fallback_sites.is_empty() {
                fallback_sites.iter().map(|s| (*s).to_owned()).collect()
            } else {
                return;
            };
            let st = entry
                .get("state")
                .and_then(Value::as_str)
                .unwrap_or("active");
            // Match oracle `province_buildings.gd:756-759`: keep existing `level > 0` while
            // `state == "building"` (mid-upgrade); only ruined/cancelled/unpaid-upkept count as 0.
            if is_ruined(entry) || st == "cancelled" || is_unpaid_upkept(bkind, entry, sv_ref) {
                return;
            }
            let lv = entry.get("level").and_then(Value::as_i64).unwrap_or(0);
            if lv <= 0 {
                return;
            }
            for sk in sites_owned {
                if let Some(cur) = levels.get_mut(&sk) {
                    *cur += lv;
                } else {
                    levels.insert(sk, lv);
                }
            }
        });
        (prov.places.clone(), levels)
    };
    const ORDER: [&str; 4] = ["minor", "small", "medium", "large"];
    for pl_s in &places {
        let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", pl_s) else {
            continue;
        };
        let Some(pl) = db.places.get_mut(pl_id) else {
            continue;
        };
        if pl.site.is_none() {
            continue;
        }
        let orig_minor = pl
            .site_grade
            .as_ref()
            .or_else(|| pl.extras.get("site_grade"))
            .and_then(Value::as_str)
            .is_some_and(|g| g == "minor")
            || pl
                .site
                .as_ref()
                .and_then(|s| s.get("grade"))
                .and_then(Value::as_str)
                .is_some_and(|g| g == "minor");
        if !orig_minor {
            continue;
        }
        // Persist original `"minor"` grade before promoting `site["grade"]` (`RC3A-P2-07`).
        if pl.site_grade.is_none() {
            pl.site_grade = Some(Value::String("minor".to_owned()));
        }
        if !pl.extras.contains_key("site_grade") {
            pl.extras
                .insert("site_grade".to_owned(), Value::String("minor".to_owned()));
        }
        let pk = pl.kind.as_deref().unwrap_or("").to_owned();
        let p_lv = if pl.qi.is_some() {
            levels_by_pk.get(&pk).copied().unwrap_or(0)
        } else {
            0
        };
        let land = pl
            .qi
            .as_ref()
            .and_then(|q| q.get("land_density"))
            .and_then(Value::as_f64)
            .or(pl.density)
            .unwrap_or(1.0)
            .max(0.0);
        let mut cap_grade = "small";
        for (min_d, g_name) in &mp.grade_by_density {
            if land >= *min_d {
                cap_grade = g_name.as_str();
                break;
            }
        }
        let cap_idx = ORDER.iter().position(|&g| g == cap_grade).unwrap_or(1);
        let Some(site) = pl.site.as_mut().and_then(Value::as_object_mut) else {
            continue;
        };
        let skind = site.get("kind").and_then(Value::as_str).unwrap_or("");
        if skind == "spirit_stone" || bcfg.growth_skip_kinds.iter().any(|skip| skip == skind) {
            continue;
        }
        let step_per = bcfg
            .growth_step_levels
            .get(skind)
            .copied()
            .unwrap_or(if skind == "beast" { 2 } else { 1 })
            .max(1);
        let next_idx = (((p_lv - 1).max(0) / step_per) as usize).min(cap_idx);
        let next_grade = ORDER[next_idx];
        let cur_grade = site.get("grade").and_then(Value::as_str).unwrap_or("minor");
        if next_grade == cur_grade {
            continue;
        }
        let grade_val = mp
            .site_grade_value
            .get(next_grade)
            .copied()
            .unwrap_or(match next_grade {
                "small" => 2500.0,
                "medium" => 10_000.0,
                "large" => 40_000.0,
                _ => 250.0,
            });
        let kind_mult = mp
            .kind_value_mult
            .get(skind)
            .copied()
            .unwrap_or(match skind {
                "linh_thach" => 0.72,
                "ore" => 0.375,
                "herb" => 0.113,
                "beast" => 1.6,
                "special" => 0.42,
                _ => 1.0,
            });
        let res = site.get("resource").and_then(Value::as_str).unwrap_or("");
        let uv = mp.unit_value.get(res).copied().unwrap_or(1.0).max(1.0);
        let prev_res = site.get("reserve").and_then(Value::as_f64).unwrap_or(0.0);
        let prev_max = site
            .get("reserve_max")
            .and_then(Value::as_f64)
            .unwrap_or(1.0)
            .max(1e-9);
        let frac = (prev_res / prev_max).clamp(0.0, 1.0);
        let raw_base = grade_val * kind_mult / uv;
        let base = gmath::snappedf(raw_base, 0.01);
        let rmax = gmath::snappedf(mp.reserve_seasons * raw_base, 0.01);
        site.insert("grade".to_owned(), Value::String(next_grade.to_owned()));
        site.insert("base_output".to_owned(), json!(base));
        site.insert("reserve_max".to_owned(), json!(rmax));
        site.insert(
            "reserve".to_owned(),
            json!(gmath::snappedf(frac * rmax, 0.01)),
        );
    }
}

/// Re-projects buildings onto `place.qi.layer2` & `works_prod` for provinces whose buildings
/// were ruined by seasonal events (`RC16-3A-P1-07`).
pub(super) fn reproject_province_buildings(db: &mut WorldDb, prov_ids: &[ProvinceId]) {
    for &pid in prov_ids {
        if let Some(prov) = db.provinces.get_mut(pid) {
            let (_, sig) = prov_bldg_proj_sig(prov);
            prov.extras.insert("bldg_proj_sig".to_owned(), json!(sig));
        }
        grow_minor_sites(db, pid);
        project_province_buildings(db, pid);
    }
}

/// Projects live active province buildings onto `place.qi.layer2` (`"by": "province"`)
/// (`province_buildings.gd:804-890`).
fn project_province_buildings(db: &mut WorldDb, pid: ProvinceId) {
    let bcfg = building_config();
    let (seat_place, places, work_rows) = {
        let Some(prov) = db.provinces.get(pid) else {
            return;
        };
        let empty_sv = OrdMap::new();
        let owned_sv =
            has_unpaid_building(prov.buildings.as_ref()).then(|| province_site_values(db, prov));
        let sv_ref = owned_sv.as_ref().unwrap_or(&empty_sv);
        let mut rows: Vec<(String, String, String, Vec<String>, i64)> = Vec::new();
        visit_buildings(prov.buildings.as_ref(), |_, bkind, entry| {
            let Some(def) = bcfg.kinds.get(bkind) else {
                return;
            };
            if !def.live || def.work.is_empty() {
                return;
            }
            let lv = effective_building_level(bkind, entry, sv_ref);
            if lv <= 0 {
                return;
            }
            let elem = entry
                .get("element")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let key = if def.element && !elem.is_empty() {
                format!("{}:{elem}", def.work)
            } else {
                def.work.clone()
            };
            rows.push((key, elem, def.acts.clone(), def.sites.clone(), lv));
        });
        (
            prov.seat_place.clone().unwrap_or_default(),
            prov.places.clone(),
            rows,
        )
    };

    // Strip previous `"by": "province"` entries before writing updated projection
    // (include `seat_place` even when not duplicated in `prov.places`, `RC16-3A-P1-07`).
    let mut touched_places: Vec<PlaceId> = Vec::new();
    let mut strip_ids: Vec<PlaceId> = Vec::with_capacity(places.len() + 1);
    for pl_s in &places {
        if let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", pl_s)
            && !strip_ids.contains(&pl_id)
        {
            strip_ids.push(pl_id);
        }
    }
    if let Some(sid) = parse_prefixed_id::<PlaceId>("l", &seat_place)
        && !strip_ids.contains(&sid)
    {
        strip_ids.push(sid);
    }
    for pl_id in strip_ids {
        if let Some(pl) = db.places.get_mut(pl_id)
            && let Some(l2) = pl
                .qi
                .as_mut()
                .and_then(|q| q.get_mut("layer2"))
                .and_then(Value::as_object_mut)
        {
            let before = l2.len();
            l2.retain(|_, v| v.get("by").and_then(Value::as_str) != Some("province"));
            if l2.len() != before && !touched_places.contains(&pl_id) {
                touched_places.push(pl_id);
            }
        }
    }

    for (key, elem, acts, sites, lv) in work_rows {
        let mut targets: Vec<PlaceId> = Vec::new();
        if acts == "seat" {
            if let Some(sid) = parse_prefixed_id::<PlaceId>("l", &seat_place)
                && db.places.get(sid).is_some_and(|p| p.qi.is_some())
            {
                targets.push(sid);
            }
        } else if acts == "all_sites" || acts == "sites" {
            for pl_s in &places {
                let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", pl_s) else {
                    continue;
                };
                let ok = db.places.get(pl_id).is_some_and(|p| {
                    p.qi.is_some()
                        && p.site.is_some()
                        && (acts == "all_sites"
                            || p.kind
                                .as_deref()
                                .is_some_and(|k| sites.iter().any(|s| s == k)))
                });
                if ok {
                    targets.push(pl_id);
                }
            }
        }
        for pl_id in targets {
            if let Some(pl) = db.places.get_mut(pl_id)
                && let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
            {
                let l2 = qi
                    .entry("layer2".to_owned())
                    .or_insert_with(|| Value::Object(Map::new()));
                if let Some(l2_map) = l2.as_object_mut() {
                    let prev_lv = l2_map
                        .get(&key)
                        .and_then(|v| {
                            (v.get("by").and_then(Value::as_str) == Some("province"))
                                .then(|| v.get("level").and_then(Value::as_i64).unwrap_or(0))
                        })
                        .unwrap_or(0);
                    let can_write = l2_map
                        .get(&key)
                        .is_none_or(|v| v.get("by").and_then(Value::as_str) == Some("province"));
                    if can_write {
                        l2_map.insert(
                            key.clone(),
                            json!({
                                "level": prev_lv + lv,
                                "unpaid": 0,
                                "element": elem,
                                "by": "province",
                            }),
                        );
                        if !touched_places.contains(&pl_id) {
                            touched_places.push(pl_id);
                        }
                    }
                }
            }
        }
    }

    // Write `place.site["works_prod"] = MapWorks.production_gain(gd, place.qi)` (`RC3A-P1-09`,
    // mirroring `province_buildings.gd:883-890`).
    for pl_id in touched_places {
        if let Some(pl) = db.places.get_mut(pl_id)
            && let Some(qi) = pl.qi.as_ref()
        {
            let prod_gain = layer2_production_gain(qi);
            if let Some(site) = pl.site.as_mut().and_then(Value::as_object_mut) {
                site.insert("works_prod".to_owned(), json!(prod_gain));
            }
        }
    }
}

/// Syncs production-weighted regional mean `access` (`reg_asum / reg_wsum`) onto
/// `markets[mk].regions[rid].acc`.
pub(super) fn sync_market_region_acc(
    db: &mut WorldDb,
    reg_wsum_map: &OrdMap<String, f64>,
    reg_asum_map: &OrdMap<String, f64>,
) {
    let mkeys = crate::economy::sorted_market_keys(db);
    for mk in mkeys {
        let Some(m) = db.markets.get_mut(&mk) else {
            continue;
        };
        if matches!(m.fields.get("regions"), Some(Value::Array(_))) {
            let mut obj = Map::new();
            if let Some(Value::Array(arr)) = m.fields.get("regions") {
                for rv in arr {
                    if let Some(rs) = rv.as_str() {
                        obj.insert(rs.to_owned(), json!({"acc": 1.0}));
                    }
                }
            }
            m.fields.insert("regions".to_owned(), Value::Object(obj));
        }
        if let Some(Value::Object(reg_map)) = m.fields.get_mut("regions") {
            for (rid, r_val) in reg_map.iter_mut() {
                let wsum = reg_wsum_map.get(rid).copied().unwrap_or(0.0);
                if wsum > 0.0 {
                    let mean_acc =
                        (reg_asum_map.get(rid).copied().unwrap_or(wsum) / wsum).clamp(0.0, 1.0);
                    if let Some(r_obj) = r_val.as_object_mut() {
                        r_obj.insert("acc".to_owned(), json!(mean_acc));
                    } else {
                        let mut r_obj = Map::new();
                        r_obj.insert("acc".to_owned(), json!(mean_acc));
                        *r_val = Value::Object(r_obj);
                    }
                }
            }
        }
    }
}

/// Zero-allocation variant of [`classify_good_class_id`].
pub(crate) fn classify_good_class_ref(good: &str) -> &str {
    if let Some(spec) = crate::economy::goods::goods_catalogue().and_then(|c| c.good(good)) {
        return spec.class_id.as_str();
    }
    if good.ends_with(|c: char| c.is_ascii_digit()) {
        return good;
    }
    if good.contains("cot") || good.contains("yeu") {
        "beast1"
    } else if good.contains("thiet")
        || good.contains("ngoc")
        || good.contains("dong")
        || good.contains("thach")
        || good.contains("kim")
    {
        "ore1"
    } else if good.contains("linh_tuyen") || good.contains("hoa_tinh") || good.contains("loi_kich")
    {
        "special1"
    } else {
        "herb1"
    }
}

/// Maps a good ID (`"ngung_khi_thao"`, `"huyen_thiet"`, ...) to its exact class ID (`"herb1"`, `"ore1"`, ...).
#[must_use]
pub fn classify_good_class_id(good: &str) -> String {
    classify_good_class_ref(good).to_owned()
}
