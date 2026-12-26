//! Land-product derivation: resource `site`s, herb grounds, herb sites and settlement `local`
//! output (`map_production.gd:197-267`, `world_builder.gd:813-916`).
//!
//! Runs as one pass over EVERY place once `hydrate_history_events_and_secrets` has created the
//! famous / hidden sites and stamped `qi.layer3`, so blessed lands feed their herbs
//! (`RC15-5B-09`) and every keyed reserve roll reaches `w_meta["ledger"]` (`RC15-5B-22`).

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PlaceId, fnv1a_32_str};
use sim_data::records_world::{HerbGroundEntry, HerbSiteRecord, PlaceLocalRecord};
use sim_data::{DataVal, GameData, PlaceRecord};
use sim_state::WorldDb;

use super::ELEMENTS;
use super::worldgen_topo::{map_res_f64, ore_for_element, site_grade_for_density};

/// Resolved land products of one place, applied after the read pass.
struct LandProducts {
    site: Option<Value>,
    herb_grounds: Option<Vec<HerbGroundEntry>>,
    herb_site: Option<HerbSiteRecord>,
    local: Option<PlaceLocalRecord>,
}

/// Derives `site`, `herb_grounds`, `herb_site` and `local` for every place and records each
/// `"reserve:<cid>"` roll into `world_ledger`.
pub(super) fn derive_land_products(
    gd: &GameData,
    db: &mut WorldDb,
    seed: u64,
    world_ledger: &mut Map<String, Value>,
) {
    let ids: Vec<PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    for lid in ids {
        let Some(pl) = db.places.get(lid) else {
            continue;
        };
        let (products, reserve_pick) = land_products_of(gd, pl, seed);
        if let Some(pick) = reserve_pick {
            world_ledger.insert(
                format!("reserve:{}", reserve_key(pl)),
                json!({"family": "reserve", "candidate": pick, "place_id": pl.id}),
            );
        }
        if let Some(pl) = db.places.get_mut(lid) {
            pl.site = products.site;
            pl.herb_grounds = products.herb_grounds;
            pl.herb_site = products.herb_site;
            pl.local = products.local;
        }
    }
}

/// Keyed-roll identity of a place: its continent id, or its own id for famous / hidden sites.
fn reserve_key(pl: &PlaceRecord) -> String {
    pl.continent_id
        .map_or_else(|| pl.id.clone(), |cid| cid.to_string())
}

fn land_products_of(gd: &GameData, pl: &PlaceRecord, seed: u64) -> (LandProducts, Option<usize>) {
    let kind = pl.kind.as_deref().unwrap_or("");
    let site_kind = pl
        .site_kind
        .as_ref()
        .and_then(Value::as_str)
        .unwrap_or(kind);
    let hidden = pl.hidden == Some(true);
    let no_site = pl.no_site == Some(true);
    let key = reserve_key(pl);
    let (site, reserve_pick) = if !hidden && !no_site && is_site_kind(gd, site_kind) {
        let (frac, pick) = reserve_start_pick(gd, "reserve", &key, seed);
        let grade = site_grade_for_place(gd, pl);
        let (resource, res_kind) = site_resource(gd, pl, site_kind);
        let site = site_json(gd, &res_kind, &resource, &grade, frac);
        (Some(site), Some(pick))
    } else {
        (None, None)
    };

    let fits = herb_fits(gd, pl);
    let has_qi = place_qi(pl).is_some();
    let herb_grounds =
        (has_qi && is_herb_ground_kind(gd, kind) && !fits.is_empty()).then(|| fits.clone());
    let herb_site = herb_grounds
        .as_deref()
        .filter(|_| !no_site)
        .map(|g| herb_site_of(gd, pl, g, &key, seed));
    let local = (has_qi && !hidden)
        .then(|| settlement_local(gd, pl, kind, fits))
        .flatten();
    (
        LandProducts {
            site,
            herb_grounds,
            herb_site,
            local,
        },
        reserve_pick,
    )
}

fn place_qi(pl: &PlaceRecord) -> Option<&Map<String, Value>> {
    pl.qi
        .as_ref()
        .and_then(Value::as_object)
        .filter(|m| !m.is_empty())
}

fn qi_section<'a>(pl: &'a PlaceRecord, key: &str) -> Option<&'a Map<String, Value>> {
    place_qi(pl)?.get(key)?.as_object()
}

fn share_of(shares: Option<&Map<String, Value>>, el: &str) -> f64 {
    shares
        .and_then(|m| m.get(el))
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
}

/// `LandQi.effective_base_density(place, true)`: the land's own density before works.
fn land_density_of(pl: &PlaceRecord) -> f64 {
    place_qi(pl)
        .and_then(|q| q.get("land_density"))
        .and_then(Value::as_f64)
        .or(pl.density)
        .unwrap_or(1.0)
}

fn site_grade_for_place(gd: &GameData, pl: &PlaceRecord) -> String {
    if let Some(ov) = pl.site_grade.as_ref().and_then(Value::as_str)
        && gd
            .map_resources
            .config
            .get("site_grade_value")
            .and_then(|m| m.get(ov))
            .is_some()
    {
        return ov.to_owned();
    }
    site_grade_for_density(gd, land_density_of(pl)).to_owned()
}

/// Keyed `reserve_start_choices` roll: `(start fraction, candidate index)`.
fn reserve_start_pick(gd: &GameData, family: &str, key: &str, seed: u64) -> (f64, usize) {
    let choices = gd
        .map_resources
        .config
        .get("reserve_start_choices")
        .and_then(DataVal::as_list);
    match choices {
        Some(arr) if !arr.is_empty() => {
            let pick = (fnv1a_32_str(&format!("{seed}:{family}:{key}")) as usize) % arr.len();
            (arr[pick].as_f64().unwrap_or(1.0), pick)
        }
        _ => (1.0, 0),
    }
}

fn grade_value(gd: &GameData, grade: &str) -> f64 {
    let fallback = match grade {
        "large" => 40_000.0,
        "medium" => 10_000.0,
        "minor" => 250.0,
        _ => 2_500.0,
    };
    map_res_f64(gd, "site_grade_value", grade, fallback)
}

/// Exact v1 `map_production.gd:197-222` Formula H/I `(base_output, reserve_max, reserve)`.
fn reserve_triplet(gd: &GameData, raw_base: f64, reserve_frac: f64) -> (f64, f64, f64) {
    let reserve_seasons = gd
        .map_resources
        .config
        .get("reserve_seasons")
        .and_then(DataVal::as_f64)
        .unwrap_or(60.0);
    let cents = |v: f64| (v * 100.0).round() / 100.0;
    let base = cents(raw_base);
    let rmax = cents(reserve_seasons * base);
    (base, rmax, cents(rmax * reserve_frac))
}

fn site_json(gd: &GameData, kind: &str, resource: &str, grade: &str, reserve_frac: f64) -> Value {
    let kind_mult = map_res_f64(
        gd,
        "kind_value_mult",
        kind,
        match kind {
            "linh_thach" => 0.72,
            "ore" => 0.375,
            "beast" => 1.6,
            "special" => 0.42,
            _ => 0.113,
        },
    );
    let unit_val = map_res_f64(gd, "unit_value", resource, 1.0).max(1.0);
    let raw = grade_value(gd, grade) * kind_mult / unit_val;
    let (base, rmax, res) = reserve_triplet(gd, raw, reserve_frac);
    json!({
        "kind": kind, "resource": resource, "grade": grade, "base_output": base,
        "last_output": 0.0, "reserve": res, "reserve_max": rmax,
        "worked": true, "scar": 1.0,
    })
}

fn is_site_kind(gd: &GameData, kind: &str) -> bool {
    if let Some(list) = gd
        .map_resources
        .config
        .get("site_kinds")
        .and_then(DataVal::as_list)
    {
        return list.iter().any(|v| v.as_str() == Some(kind));
    }
    matches!(
        kind,
        "mine" | "spirit_vein" | "beast_lair" | "hot_spring" | "lava_vent" | "lightning_wood"
    )
}

fn is_herb_ground_kind(gd: &GameData, kind: &str) -> bool {
    if let Some(list) = gd
        .map_resources
        .config
        .get("herb_ground")
        .and_then(|m| m.get("kinds"))
        .and_then(DataVal::as_list)
    {
        return list.iter().any(|v| v.as_str() == Some(kind));
    }
    matches!(
        kind,
        "peak"
            | "volcano"
            | "gorge"
            | "lake"
            | "island"
            | "forest"
            | "spirit_vein"
            | "blessed_land"
            | "secret_realm"
            | "ruin"
            | "abode"
            | "beast_lair"
            | "hot_spring"
            | "lava_vent"
            | "lightning_wood"
    )
}

/// Rule 20 `site_resource`: `(resource, kind)` a site yields.
fn site_resource(gd: &GameData, pl: &PlaceRecord, site_kind: &str) -> (String, String) {
    let cfg = &gd.map_resources.config;
    if let Some(r) = pl
        .resource
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        let rk = cfg
            .get("resource_kind")
            .and_then(|m| m.get(r))
            .and_then(DataVal::as_str)
            .unwrap_or("ore");
        return (r.to_owned(), rk.to_owned());
    }
    let cfg_f = |k: &str, fb: f64| cfg.get(k).and_then(DataVal::as_f64).unwrap_or(fb);
    let shares = qi_section(pl, "shares");
    let earth_metal = share_of(shares, "tho") + share_of(shares, "kim");
    if site_kind == "spirit_vein"
        || (land_density_of(pl) >= cfg_f("linh_thach_density_min", 1.0)
            && earth_metal >= cfg_f("linh_thach_shares_min", 50.0))
    {
        return ("linh_thach".to_owned(), "linh_thach".to_owned());
    }
    let mut top = "tho";
    for el in ELEMENTS {
        if share_of(shares, el) > share_of(shares, top) {
            top = el;
        }
    }
    (ore_for_element(gd, top), "ore".to_owned())
}

fn climate_band(val: f64, ideal: f64, tol: f64, fall: f64) -> f64 {
    let diff = (val - ideal).abs();
    if diff <= tol {
        1.0
    } else if fall <= 1e-6 {
        0.0
    } else {
        (1.0 - (diff - tol) / fall).max(0.0)
    }
}

/// Active `qi.layer3` contribution: `(density add capped at density_cap_l3, element pushes)`.
fn active_layer3(gd: &GameData, pl: &PlaceRecord) -> (f64, OrdMap<String, f64>) {
    let mut add_d = 0.0_f64;
    let mut pushes: OrdMap<String, f64> = OrdMap::new();
    let items = place_qi(pl)
        .and_then(|q| q.get("layer3"))
        .and_then(Value::as_array);
    for item in items.into_iter().flatten() {
        if item.get("active").and_then(Value::as_bool) != Some(true) {
            continue;
        }
        add_d += item.get("dD").and_then(Value::as_f64).unwrap_or(0.0);
        for (el, v) in item
            .get("push")
            .and_then(Value::as_object)
            .into_iter()
            .flatten()
        {
            let sum = pushes.get(el).copied().unwrap_or(0.0) + v.as_f64().unwrap_or(0.0);
            pushes.insert(el.clone(), sum);
        }
    }
    let cap = gd
        .world_map_config
        .match_rules
        .get("density_cap_l3")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    (add_d.min(cap), pushes)
}

/// Herbs growing at `fit >= fit_min` here (`HerbFit.fit_value`, Formula G), rounded to `0.01`.
fn herb_fits(gd: &GameData, pl: &PlaceRecord) -> Vec<HerbGroundEntry> {
    let (Some(temp_c), Some(rain_mm)) = (pl.temp_c, pl.rain_mm) else {
        return Vec::new();
    };
    if place_qi(pl).is_none() {
        return Vec::new();
    }
    let ci = &gd.world_map_config.climate_index;
    let index = |key: &str, val: f64, fb: (f64, f64)| {
        let (lo, hi) = ci
            .get(key)
            .and_then(DataVal::as_list)
            .filter(|l| l.len() >= 2)
            .map_or(fb, |l| {
                (l[0].as_f64().unwrap_or(fb.0), l[1].as_f64().unwrap_or(fb.1))
            });
        ((val - lo) / (hi - lo).max(1.0) * 100.0).clamp(0.0, 100.0)
    };
    let cl_t = index("t_c", temp_c, (-10.0, 40.0));
    let cl_r = index("r_mm", rain_mm, (0.0, 1600.0));

    let fit_cfg = &gd.items_herbs.fit;
    let fit_f = |k: &str, fb: f64| fit_cfg.get(k).and_then(DataVal::as_f64).unwrap_or(fb);
    let e_floor = fit_f("elem_floor", 0.3);
    let s_full_base = fit_f("elem_full_share", 25.0).max(1.0);
    let s_full_var = fit_f("elem_full_share_variant", 15.0).max(1.0);
    let fall = fit_f("fall", 30.0);
    let d_needs = fit_cfg
        .get("density_need_by_rarity")
        .and_then(DataVal::as_list);
    let fit_min = gd
        .map_resources
        .config
        .get("herb_ground")
        .and_then(|m| m.get("fit_min"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.6);

    let shares = qi_section(pl, "shares");
    let variants = qi_section(pl, "variants");
    let (l3_d, l3_push) = active_layer3(gd, pl);
    let d_eff = pl.density.unwrap_or(1.0) + l3_d;

    let mut fits: Vec<HerbGroundEntry> = Vec::new();
    for (_, _, h) in gd.items_herbs.herbs.iter() {
        let single = std::slice::from_ref(&h.element);
        let elems = if h.elements.is_empty() {
            single
        } else {
            h.elements.as_slice()
        };
        let mut f_e = -1.0_f64;
        for el in elems.iter().filter(|e| !e.is_empty()) {
            let is_base = shares.is_some_and(|m| m.contains_key(el));
            let (src, s_full) = if is_base {
                (shares, s_full_base)
            } else {
                (variants, s_full_var)
            };
            let share = share_of(src, el) + l3_push.get(el).copied().unwrap_or(0.0);
            f_e = f_e.max(e_floor + (1.0 - e_floor) * (share / s_full).min(1.0));
        }
        if f_e < 0.0 {
            f_e = e_floor;
        }
        let f_t = climate_band(cl_t, h.temp_ideal, h.temp_tol, fall);
        let f_r = climate_band(cl_r, h.rain_ideal, h.rain_tol, fall);
        let d_need = d_needs
            .and_then(|l| l.get(h.rarity as usize).or_else(|| l.last()))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        // Oracle `HerbFit._density_factor`: `min(1, D / D_need)^2`.
        let f_d = if d_need <= 0.0 {
            1.0
        } else {
            let r = (d_eff / d_need).clamp(0.0, 1.0);
            r * r
        };
        let fit = f_e * f_t * f_r * f_d;
        if fit >= fit_min {
            fits.push(HerbGroundEntry {
                herb: h.id.clone(),
                fit: (fit * 100.0).round() / 100.0,
            });
        }
    }
    fits
}

/// Best-fitting herb of `grounds` (ties to the lowest herb id).
fn best_fit_herb(grounds: &[HerbGroundEntry]) -> Option<String> {
    grounds
        .iter()
        .max_by(|a, b| {
            a.fit
                .total_cmp(&b.fit)
                .then_with(|| b.herb.as_str().cmp(a.herb.as_str()))
        })
        .map(|g| g.herb.clone())
}

fn herb_site_of(
    gd: &GameData,
    pl: &PlaceRecord,
    grounds: &[HerbGroundEntry],
    key: &str,
    seed: u64,
) -> HerbSiteRecord {
    let grade = site_grade_for_place(gd, pl);
    let (frac, _) = reserve_start_pick(gd, "herb_reserve", key, seed);
    let raw = grade_value(gd, &grade) * map_res_f64(gd, "kind_value_mult", "herb", 0.113);
    let (base_output, reserve_max, reserve) = reserve_triplet(gd, raw, frac);
    HerbSiteRecord {
        resource: "herb".to_owned(),
        kind: "herb".to_owned(),
        grade,
        main_herb: best_fit_herb(grounds),
        base_output,
        last_output: 0.0,
        reserve,
        reserve_max,
        worked: true,
        ..HerbSiteRecord::default()
    }
}

/// Formula H2 settlement record (`MapProduction.init_local`); `None` off `w_size` kinds.
fn settlement_local(
    gd: &GameData,
    pl: &PlaceRecord,
    kind: &str,
    herbs: Vec<HerbGroundEntry>,
) -> Option<PlaceLocalRecord> {
    let so = gd.map_resources.config.get("settlement_output");
    let w_size = so
        .and_then(|s| s.get("w_size")?.get(kind)?.as_f64())
        .or(match kind {
            "village" => Some(1.0),
            "market" => Some(3.0),
            "town" | "sect_hall" | "minor_seat" => Some(4.0),
            "city" | "great_seat" => Some(8.0),
            _ => None,
        })?;
    let liv = pl.livability.filter(|&l| l > 0.0).unwrap_or_else(|| {
        so.and_then(|s| s.get("livability_default"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0)
    });
    let pop = ((w_size * liv) * 1000.0).round() / 1000.0;
    let shares = qi_section(pl, "shares");
    let mut top = "moc";
    for el in ["hoa", "tho", "kim", "thuy"] {
        if share_of(shares, el) > share_of(shares, top) {
            top = el;
        }
    }
    Some(PlaceLocalRecord {
        pop: Some(pop),
        pop0: Some(pop),
        s_top: Some(share_of(shares, top)),
        ore: Some(ore_for_element(gd, top)),
        last_ore: Some(0.0),
        herbs,
        last_herbs: OrdMap::new(),
    })
}

/// Stamps `region.population` = living non-beast heads located in each region
/// (`world_builder.gd::_refresh_region_populations`, `RC15-5B-26`).
pub(super) fn refresh_region_populations(db: &mut WorldDb) {
    let mut heads: OrdMap<String, f64> = OrdMap::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid).filter(|p| p.alive && !p.is_beast) else {
            continue;
        };
        let region = p
            .location_id
            .as_deref()
            .and_then(|s| sim_state::parse_prefixed_id::<PlaceId>("l", s))
            .and_then(|lid| db.places.get(lid))
            .and_then(|pl| pl.region_id.clone());
        if let Some(rid) = region {
            let n = heads.get(&rid).copied().unwrap_or(0.0) + 1.0;
            heads.insert(rid, n);
        }
    }
    let ids: Vec<sim_core::RegionId> = db.regions.iter().map(|(id, _)| id).collect();
    for rid in ids {
        if let Some(r) = db.regions.get_mut(rid) {
            r.population = Some(heads.get(&r.id).copied().unwrap_or(0.0));
        }
    }
}
