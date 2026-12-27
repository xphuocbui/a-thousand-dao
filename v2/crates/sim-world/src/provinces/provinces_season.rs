//! Seasonal province dynamics (`S6_provinces`).
//!
//! Mirrors `src/gameplay/world/provinces_season.gd` and `assets/data/provinces.json`:
//! - wilderness-to-settlement BFS output propagation within `wild_hops`
//! - infrastructure, access score, and under-connected state tracking
//! - annual Spring population dynamics (F3)
//! - keyed seasonal province events (`blight`, `raid`, `beast_tide`) with zero `session.rng` draws.

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Map, Value, json};
use sim_core::{OrdMap, ProvinceId, RegionId, gmath};
use sim_data::GameData;
use sim_state::WorldDb;

use super::buildings::{
    building_config, has_unpaid_building, province_site_values, visit_buildings,
};
use super::provinces_events::{
    ModRollCtx, SpringPopCtx, build_reg_at_war, build_reg_cover, build_reg_local_demand, is_ruined,
    is_unpaid_upkept, tick_and_roll_modifiers, update_spring_population,
};
use super::provinces_season_steps::{
    advance_province_buildings_season, build_gp_shock_mults, gp_herb_good_for_province,
    reproject_province_buildings, sync_market_region_acc,
};
use super::provinces_topo::province_topo;
use crate::bilingual::{BilingualEvent, log_bilingual};
use crate::demographics::s2_people::fast_parse_province_id;
use crate::demographics::s2_people::fast_parse_region_id;
use crate::economy::ord_map_to_json;
use crate::tick_ctx::NewsEntry;

/// Parsed `assets/data/provinces.json` configuration.
#[derive(Debug, Clone, Deserialize)]
pub struct ProvinceConfig {
    pub provinces_version: i64,
    pub secondary_share: f64,
    pub wild_hops: usize,
    pub base_slots: OrdMap<String, i64>,
    pub slot_pop_step: f64,
    pub wild_slots: i64,
    pub population: PopulationConfig,
    pub access: AccessConfig,
    pub economy_reads_provinces: bool,
    pub events: ProvinceEventsConfig,
}

#[derive(Debug, Clone, Deserialize)]
pub struct PopulationConfig {
    pub cap0: f64,
    pub g: f64,
    pub famine_cover: f64,
    pub f_fam: f64,
    pub f_war: f64,
    pub pop_floor: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct AccessConfig {
    pub infra0: OrdMap<String, f64>,
    pub i_road: f64,
    pub i_river: f64,
    pub river_cap: i64,
    pub start_access_min: f64,
    pub raw_kinds: Vec<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ProvinceEventsConfig {
    pub strained_access: f64,
    pub log: bool,
    pub kinds: OrdMap<String, ProvinceEventKind>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ProvinceEventKind {
    pub chance: f64,
    #[serde(rename = "where")]
    pub where_kind: String,
    pub stat: String,
    pub scope: String,
    pub value: f64,
    pub seasons: i64,
    pub wall_soften: f64,
    #[serde(default)]
    pub ruin_chance: f64,
    pub source: String,
    pub news: String,
}

static PROVINCE_CFG_CACHE: OnceLock<ProvinceConfig> = OnceLock::new();

fn default_province_config() -> ProvinceConfig {
    let mut base_slots = OrdMap::new();
    for (k, v) in [
        ("village", 2),
        ("market", 3),
        ("town", 3),
        ("sect_hall", 3),
        ("minor_seat", 4),
        ("city", 5),
        ("great_seat", 6),
    ] {
        base_slots.insert(k.to_owned(), v);
    }
    let mut infra0 = OrdMap::new();
    for (k, v) in [
        ("village", 100.0),
        ("market", 200.0),
        ("town", 200.0),
        ("sect_hall", 200.0),
        ("minor_seat", 300.0),
        ("city", 400.0),
        ("great_seat", 600.0),
    ] {
        infra0.insert(k.to_owned(), v);
    }
    ProvinceConfig {
        provinces_version: 2,
        secondary_share: 0.35,
        wild_hops: 6,
        base_slots,
        slot_pop_step: 8.0,
        wild_slots: 1,
        population: PopulationConfig {
            cap0: 0.2,
            g: 0.03,
            famine_cover: 0.6,
            f_fam: 0.2,
            f_war: 0.05,
            pop_floor: 0.3,
        },
        access: AccessConfig {
            infra0,
            i_road: 40.0,
            i_river: 25.0,
            river_cap: 20,
            start_access_min: 0.5,
            raw_kinds: vec![
                "herb".to_owned(),
                "ore".to_owned(),
                "beast".to_owned(),
                "special".to_owned(),
            ],
        },
        economy_reads_provinces: true,
        events: ProvinceEventsConfig {
            strained_access: 0.7,
            log: true,
            kinds: OrdMap::new(),
        },
    }
}

/// Parses a [`ProvinceConfig`] directly from loaded [`GameData`].
#[must_use]
pub fn province_config_from_gd(gd: &GameData) -> ProvinceConfig {
    if gd.provinces_rules.config.is_empty() {
        return default_province_config();
    }
    let mut obj = ord_map_to_json(&gd.provinces_rules.config);
    if let Value::Object(map) = &mut obj {
        map.entry("provinces_version".to_owned())
            .or_insert_with(|| json!(i64::from(gd.provinces_rules.provinces_version.max(1))));
    }
    serde_json::from_value(obj).unwrap_or_else(|_| default_province_config())
}

/// Seeds cached [`ProvinceConfig`] from loaded [`GameData`].
pub fn init_province_config_from_gd(gd: &GameData) {
    if !gd.provinces_rules.config.is_empty() {
        let _ = PROVINCE_CFG_CACHE.set(province_config_from_gd(gd));
    }
}

/// Returns cached [`ProvinceConfig`] seeded via [`init_province_config_from_gd`].
#[must_use]
pub fn province_config() -> &'static ProvinceConfig {
    static FALLBACK: OnceLock<ProvinceConfig> = OnceLock::new();
    PROVINCE_CFG_CACHE
        .get()
        .unwrap_or_else(|| FALLBACK.get_or_init(default_province_config))
}

/// Cached per-season province summary consumed by `S7_economy` and `S7a_money`.
#[derive(Debug, Default, Clone)]
pub struct ProvEconCache {
    /// Per-province production total (`ProvinceId` -> total value).
    pub prod_total: OrdMap<ProvinceId, f64>,
    /// Per-province access score (`0.0..=1.0`).
    pub access: OrdMap<ProvinceId, f64>,
    /// Per-region production value grouped by good class (`region_id` -> class -> value).
    pub reg_val_by_class: OrdMap<String, OrdMap<String, f64>>,
}

/// Report emitted by `s6_provinces`.
#[derive(Debug, Default, Clone)]
pub struct ProvinceSeasonReport {
    /// Number of provinces updated.
    pub provinces_updated: usize,
    /// Number of new province events triggered this season.
    pub events_triggered: usize,
    /// Economic cache passed into `S7_economy` / `S7a_money`.
    pub econ_cache: ProvEconCache,
    /// News entries generated by province events.
    pub news: Vec<NewsEntry>,
}

/// Runs `S6_provinces` for `(season, year)` using keyed FNV-1a RNG (zero `session.rng` draws).
pub fn s6_provinces(
    db: &mut WorldDb,
    season: u32,
    year: i32,
    seed_str: &str,
) -> ProvinceSeasonReport {
    let cfg = province_config();
    let mut report = ProvinceSeasonReport::default();

    let max_pid = db.provinces.next_id() as usize + 1;
    let max_rid = db.regions.next_id() as usize + 1;
    let mut prov_ids = Vec::with_capacity(db.provinces.len());
    let mut prov_rid = vec![0_u32; max_pid];
    let mut reg_names: Vec<String> = vec![String::new(); max_rid];
    for (rid, reg) in db.regions.iter() {
        let ridx = rid.as_u32() as usize;
        if ridx < reg_names.len() {
            reg_names[ridx] = reg.id.clone();
        }
    }
    for (pid, prov) in db.provinces.iter() {
        let idx = pid.as_u32() as usize;
        prov_ids.push(pid);
        if idx < prov_rid.len() {
            prov_rid[idx] = fast_parse_region_id(&prov.region_id).map_or(0, |r| r.as_u32());
        }
    }

    let topo = province_topo(db, cfg.wild_hops, &prov_ids);
    let is_settlement = &topo.is_settlement;
    let wild_hits = &topo.wild_hits;

    // Step 1: advance province building construction timers, grow minor sites, and project layer-2
    // works onto places BEFORE events and production (`RC6-03-P2-08`, `province_buildings.gd:634`).
    advance_province_buildings_season(db, &prov_ids);

    // Lazily precompute site values ONLY for provinces that actually have an unpaid building.
    let empty_sv = OrdMap::new();
    let mut site_vals_by_pid: Vec<Option<OrdMap<String, f64>>> = vec![None; max_pid];
    for &pid in &prov_ids {
        if let Some(prov) = db.provinces.get(pid)
            && has_unpaid_building(prov.buildings.as_ref())
        {
            site_vals_by_pid[pid.as_u32() as usize] = Some(province_site_values(db, prov));
        }
    }

    let abs_s = i64::from(year) * 4 + i64::from(season);
    let mut new_events: Vec<BilingualEvent> = Vec::new();
    let roll_ctx = ModRollCtx {
        cfg,
        abs_s,
        year,
        season,
        seed_str,
    };
    let gp_shock_mults = build_gp_shock_mults(db, max_pid);
    let mut onset_shocks: Vec<(String, &'static str)> = Vec::new();
    let mut ruined_pids: Vec<ProvinceId> = Vec::new();
    // Roll modifiers across ALL provinces first so wilderness blight scales forwarded output.
    let mut rolled_by_pid: Vec<Option<super::provinces_events::ModRollOutcome>> =
        vec![None; max_pid];
    for &pid in &prov_ids {
        let pidx = pid.as_u32() as usize;
        let smult = gp_shock_mults[pidx];
        let sv_ref = site_vals_by_pid[pidx].as_ref().unwrap_or(&empty_sv);
        if let Some(prov) = db.provinces.get_mut(pid) {
            let r = tick_and_roll_modifiers(prov, &roll_ctx, smult, sv_ref, &mut new_events);
            for &cause in &r.onset_shocks {
                onset_shocks.push((prov.id.clone(), cause));
            }
            if r.bldg_ruined {
                ruined_pids.push(pid);
            }
            rolled_by_pid[pidx] = Some(r);
        }
    }
    if !ruined_pids.is_empty() {
        reproject_province_buildings(db, &ruined_pids);
    }
    for (vid, cause) in onset_shocks {
        super::great_projects_tick::enqueue_shock(db, &vid, cause);
    }

    // Step 2: run GreatProjects season_step BEFORE computing `gp_flows` and Spring population
    // (`RC6-03-P2-08`, `provinces_season.gd:32-44`) so completed stages take effect immediately.
    let _ = super::great_projects_sim::season_step(db, year, season);

    let gp_flows = super::great_projects::province_flow_maps(db);
    let mut gp_infra_by_pid = vec![0.0_f64; max_pid];
    let mut gp_cap_by_pid = vec![0.0_f64; max_pid];
    let mut gp_herb_by_pid = vec![0.0_f64; max_pid];
    for (pstr, &v) in gp_flows.infra.iter() {
        if let Some(pid) = fast_parse_province_id(pstr)
            && (pid.as_u32() as usize) < max_pid
        {
            gp_infra_by_pid[pid.as_u32() as usize] = v;
        }
    }
    for (pstr, &v) in gp_flows.cap_b.iter() {
        if let Some(pid) = fast_parse_province_id(pstr)
            && (pid.as_u32() as usize) < max_pid
        {
            gp_cap_by_pid[pid.as_u32() as usize] = v;
        }
    }
    for (pstr, &v) in gp_flows.herb_out.iter() {
        if let Some(pid) = fast_parse_province_id(pstr)
            && (pid.as_u32() as usize) < max_pid
        {
            gp_herb_by_pid[pid.as_u32() as usize] = v;
        }
    }

    // Intern goods & their class IDs once per season (eliminating per-province String clones).
    struct SeasonInterner {
        good_ids: OrdMap<String, u16>,
        good_names: Vec<String>,
        class_ids: OrdMap<String, u16>,
        class_names: Vec<String>,
        good_class_idx: Vec<u16>,
        good_kind_idx: Vec<u8>,
    }
    impl SeasonInterner {
        fn intern(&mut self, good: &str) -> (u16, u16) {
            if let Some(&id) = self.good_ids.get(good) {
                return (id, self.good_class_idx[id as usize]);
            }
            let id = self.good_names.len() as u16;
            let cls = classify_good_class_ref(good);
            let cid = if let Some(&c) = self.class_ids.get(cls) {
                c
            } else {
                let c = self.class_names.len() as u16;
                let cls_s = cls.to_owned();
                self.class_names.push(cls_s.clone());
                self.class_ids.insert(cls_s, c);
                c
            };
            let kind_b = if cls.starts_with("herb") {
                0
            } else if cls.starts_with("ore") {
                1
            } else if cls.starts_with("beast") {
                2
            } else if cls.starts_with("special") {
                3
            } else {
                4
            };
            let g_s = good.to_owned();
            self.good_names.push(g_s.clone());
            self.good_ids.insert(g_s, id);
            self.good_class_idx.push(cid);
            self.good_kind_idx.push(kind_b);
            (id, cid)
        }
    }
    let mut interner = SeasonInterner {
        good_ids: OrdMap::new(),
        good_names: Vec::with_capacity(128),
        class_ids: OrdMap::new(),
        class_names: Vec::with_capacity(24),
        good_class_idx: Vec::with_capacity(128),
        good_kind_idx: Vec::with_capacity(128),
    };
    let push_prod = |dst: &mut Vec<(u16, f64)>, gid: u16, add_v: f64| {
        if let Some((_, cur)) = dst.iter_mut().find(|(g, _)| *g == gid) {
            *cur += add_v;
        } else {
            dst.push((gid, add_v));
        }
    };
    let scale_with_mods = |cls_name: &str, val: f64, mods: &[(String, f64, bool)]| -> f64 {
        if mods.is_empty() {
            return val.max(0.0);
        }
        let mut inc = 0.0_f64;
        let mut more = 1.0_f64;
        for (scope, m, is_more) in mods {
            if scope.is_empty()
                || crate::economy::world_economy::kind_of_class(cls_name) == scope.as_str()
            {
                if *is_more {
                    more *= (1.0 + *m).max(0.0);
                } else {
                    inc += *m;
                }
            }
        }
        (val * (1.0 + inc).max(0.0) * more).max(0.0)
    };

    // Propagate modifier-scaled wilderness output to nearest settlement provinces using cached BFS hits,
    // then apply each settlement province's own modifiers to the combined total (`RC6-03-P2-17`).
    let mut prod_vals: Vec<Vec<(u16, f64)>> = vec![Vec::new(); max_pid];
    for &pid in &prov_ids {
        let idx = pid.as_u32() as usize;
        let Some(prov) = db.provinces.get(pid) else {
            continue;
        };
        if is_settlement[idx] {
            if let Some(obj) = prov.own_value.as_ref().and_then(Value::as_object) {
                for (k, v) in obj {
                    if let Some(fv) = v.as_f64()
                        && fv > 0.0
                    {
                        let (gid, _) = interner.intern(k);
                        push_prod(&mut prod_vals[idx], gid, fv);
                    }
                }
            }
            let gp_h = gp_herb_by_pid[idx];
            if gp_h > 0.0 {
                let herb_good = gp_herb_good_for_province(db, prov);
                let (herb_gid, _) = interner.intern(&herb_good);
                push_prod(&mut prod_vals[idx], herb_gid, gp_h);
            }
        } else {
            let hits = &wild_hits[idx];
            if hits.is_empty() {
                continue;
            }
            let Some(obj) = prov.own_value.as_ref().and_then(Value::as_object) else {
                continue;
            };
            if obj.is_empty() {
                continue;
            }
            let mods = rolled_by_pid[idx]
                .as_ref()
                .map_or(&[][..], |r| r.prod_mods.as_slice());
            let share = 1.0 / (hits.len() as f64);
            for (k, v) in obj {
                if let Some(fv) = v.as_f64()
                    && fv > 0.0
                {
                    let (gid, cid) = interner.intern(k);
                    let adj_w =
                        scale_with_mods(&interner.class_names[cid as usize], fv, mods) * share;
                    if adj_w > 0.0 {
                        for &tpid in hits {
                            push_prod(&mut prod_vals[tpid.as_u32() as usize], gid, adj_w);
                        }
                    }
                }
            }
        }
    }
    // Apply settlement modifiers to combined own_value + gp_herb + gathered wilderness (`provinces_season.gd:1174`).
    for &pid in &prov_ids {
        let idx = pid.as_u32() as usize;
        if !is_settlement[idx] {
            continue;
        }
        let mods = rolled_by_pid[idx]
            .as_ref()
            .map_or(&[][..], |r| r.prod_mods.as_slice());
        if mods.is_empty() {
            continue;
        }
        for (gid, val) in &mut prod_vals[idx] {
            let cid = interner.good_class_idx[*gid as usize];
            *val = scale_with_mods(&interner.class_names[cid as usize], *val, mods);
        }
        prod_vals[idx].retain(|(_, v)| *v > 0.0);
    }
    let SeasonInterner {
        good_names,
        class_names,
        good_class_idx,
        good_kind_idx,
        ..
    } = interner;

    // Identify regions whose holder is currently at war, cover, and local demand using dense Vecs.
    let reg_at_war = build_reg_at_war(db, max_rid);
    let reg_cover = build_reg_cover(db, max_rid);
    let reg_dl = build_reg_local_demand(db, max_rid);
    let mut cap_mult_by_pid = vec![1.0_f64; max_pid];
    let mut tide_by_pid = vec![false; max_pid];
    for &pid in &prov_ids {
        let pidx = pid.as_u32() as usize;
        if let Some(rolled) = rolled_by_pid[pidx].as_ref() {
            cap_mult_by_pid[pidx] = rolled.cap_mod_mult;
            tide_by_pid[pidx] = rolled.has_tide;
        }
    }
    // Spring annual population growth runs BEFORE usage/access (`RC16-3A-P1-07`).
    if season == 0 {
        let pop_ctx = SpringPopCtx {
            reg_cover: &reg_cover,
            reg_at_war: &reg_at_war,
            cap_mult_by_pid: &cap_mult_by_pid,
            tide_by_pid: &tide_by_pid,
            gp_cap_b: &gp_cap_by_pid,
            site_vals_by_pid: &site_vals_by_pid,
            prov_rid: &prov_rid,
            max_rid,
        };
        update_spring_population(db, &prov_ids, cfg, &pop_ctx);
    }

    let mut reg_pop_totals = vec![0.0_f64; max_rid];
    for &pid in &prov_ids {
        let idx = pid.as_u32() as usize;
        if is_settlement[idx]
            && let Some(prov) = db.provinces.get(pid)
        {
            let ridx = prov_rid[idx] as usize;
            if ridx < reg_pop_totals.len() {
                reg_pop_totals[ridx] += prov.population.unwrap_or(0.0).max(0.0);
            }
        }
    }

    let mut reg_val_by_class_dense: Vec<Vec<(u16, f64)>> = vec![Vec::new(); max_rid];
    let mut reg_val_by_good_dense: Vec<Vec<(u16, f64)>> = vec![Vec::new(); max_rid];
    let mut reg_has_prov = vec![false; max_rid];
    let mut reg_wsum = vec![0.0_f64; max_rid];
    let mut reg_asum = vec![0.0_f64; max_rid];
    let mut reg_totals = vec![0.0_f64; max_rid];
    let bld_defs = &building_config().kinds;

    for &pid in &prov_ids {
        let pidx = pid.as_u32() as usize;
        let Some(prov) = db.provinces.get_mut(pid) else {
            continue;
        };
        let Some(rolled) = rolled_by_pid[pidx].as_ref() else {
            continue;
        };
        report.provinces_updated += 1;
        let ridx = prov_rid[pidx] as usize;

        let pv_list = &prod_vals[pidx];
        let mut total_prod = 0.0;
        let mut kind_vals = [0.0_f64; 4];
        for &(gid, v) in pv_list {
            let adj_v = v.max(0.0);
            if adj_v > 0.0 {
                total_prod += adj_v;
                let kb = good_kind_idx[gid as usize] as usize;
                if kb < 4 {
                    kind_vals[kb] += adj_v;
                }
            }
        }
        let same_pv = matches!(
            prov.production_value.as_ref(),
            Some(Value::Object(existing))
                if existing.len() == pv_list.len()
                    && pv_list.iter().all(|&(gid, v)| {
                        existing
                            .get(&good_names[gid as usize])
                            .and_then(Value::as_f64)
                            .is_some_and(|e| e.to_bits() == v.max(0.0).to_bits())
                    })
        );
        if !same_pv {
            let mut pval_obj = Map::with_capacity(pv_list.len());
            for &(gid, v) in pv_list {
                let adj_v = v.max(0.0);
                if adj_v > 0.0 {
                    pval_obj.insert(good_names[gid as usize].clone(), json!(adj_v));
                }
            }
            prov.production_value = Some(Value::Object(pval_obj));
        }
        prov.production_total = Some(total_prod);
        if ridx < reg_totals.len() {
            reg_totals[ridx] += total_prod;
        }

        let v_tot: f64 = kind_vals.iter().sum();
        let access = if is_settlement[pidx] {
            let seat_kind = prov.seat_kind.as_deref().unwrap_or("village");
            let infra0 = cfg.access.infra0.get(seat_kind).copied().unwrap_or(100.0);
            let river_n = prov.river_tiles.unwrap_or(0).clamp(0, cfg.access.river_cap) as f64;
            let road_n = prov.road_tiles.unwrap_or(0).max(0) as f64;
            let sv_ref = site_vals_by_pid[pidx].as_ref().unwrap_or(&empty_sv);
            let mut bld_infra = gp_infra_by_pid[pidx];
            visit_buildings(prov.buildings.as_ref(), |_, bkind, entry| {
                if !is_ruined(entry) && !is_unpaid_upkept(bkind, entry, sv_ref) {
                    let per_lv = bld_defs
                        .get(bkind)
                        .map(|d| d.infra)
                        .or_else(|| entry.get("infra").and_then(Value::as_f64))
                        .unwrap_or(0.0);
                    bld_infra +=
                        per_lv * (entry.get("level").and_then(Value::as_i64).unwrap_or(0) as f64);
                }
            });
            let land_plus_built =
                (infra0 + road_n * cfg.access.i_road + river_n * cfg.access.i_river + bld_infra)
                    .max(0.0);
            let pop_v = prov.population.unwrap_or(0.0).max(0.0);
            let reg_pop = reg_pop_totals.get(ridx).copied().unwrap_or(0.0);
            let usage = if let Some(dr) = reg_dl.get(ridx).and_then(|o| o.as_ref())
                && reg_pop > 0.0
                && pop_v > 0.0
            {
                (0..4)
                    .map(|i| (kind_vals[i] - (dr[i] / reg_pop) * pop_v).abs())
                    .sum()
            } else {
                v_tot
            };
            let infra_old = match prov.infra_old {
                Some(old) => old.max(0.0),
                None => {
                    let needed = (cfg.access.start_access_min * v_tot - land_plus_built).max(0.0);
                    prov.infra_old = Some(needed);
                    needed
                }
            };
            let eff_infra = ((land_plus_built + infra_old) * rolled.infra_mod_mult).max(0.0);
            prov.usage = Some(json!(usage));
            prov.infra = Some(eff_infra);
            if usage <= eff_infra {
                1.0
            } else {
                gmath::clamp_f64(eff_infra / usage.max(1e-6), 0.0, 1.0)
            }
        } else {
            1.0
        };
        prov.access = Some(access);

        // Store RAW unscaled `adj_v` in `reg_val_by_class` (`IC-M2-08` / `RC6-03-P0-01`) so every
        // downstream consumer (`S7_economy`, `calibrate_markets`, `S7a_money`) multiplies by
        // regional `access` exactly once; accumulate weighted mean `access` separately.
        if ridx < reg_wsum.len() {
            reg_has_prov[ridx] = true;
            if v_tot > 0.0 {
                reg_wsum[ridx] += v_tot;
                reg_asum[ridx] += v_tot * access;
            }
            let r_cls = &mut reg_val_by_class_dense[ridx];
            let r_gd = &mut reg_val_by_good_dense[ridx];
            for &(gid, v) in pv_list {
                let adj_v = v.max(0.0);
                if adj_v > 0.0 {
                    let cid = good_class_idx[gid as usize];
                    push_prod(r_cls, cid, adj_v);
                    push_prod(r_gd, gid, adj_v);
                }
            }
        }

        // Serialize `prov.states` as JSON Array matching v1 `provinces_season.gd:155-195`.
        let under_c = access < cfg.events.strained_access;
        let in_war = reg_at_war.get(ridx).copied().unwrap_or(false);
        let same_states = match prov.states.as_ref() {
            Some(Value::Array(arr)) => {
                if !under_c && !rolled.has_event_mod && !in_war {
                    arr.len() == 1 && arr[0].as_str() == Some("normal")
                } else {
                    let mut idx_s = 0usize;
                    let mut ok = true;
                    for (cond, tag) in [
                        (under_c, "under_connected"),
                        (rolled.has_event_mod, "struck"),
                        (in_war, "war_touched"),
                    ] {
                        if cond {
                            if arr.get(idx_s).and_then(Value::as_str) != Some(tag) {
                                ok = false;
                                break;
                            }
                            idx_s += 1;
                        }
                    }
                    ok && idx_s == arr.len()
                }
            }
            _ => false,
        };
        if !same_states {
            let states_arr: Vec<Value> = if !under_c && !rolled.has_event_mod && !in_war {
                vec![Value::String("normal".to_owned())]
            } else {
                let mut st = Vec::with_capacity(3);
                if under_c {
                    st.push(Value::String("under_connected".to_owned()));
                }
                if rolled.has_event_mod {
                    st.push(Value::String("struck".to_owned()));
                }
                if in_war {
                    st.push(Value::String("war_touched".to_owned()));
                }
                st
            };
            prov.states = Some(Value::Array(states_arr));
        }

        report.econ_cache.prod_total.insert(pid, total_prod);
        report.econ_cache.access.insert(pid, access);
    }

    // Build `reg_val_by_class` and lookup for market `acc` sync.
    let mut reg_val_by_class: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    let mut reg_wsum_map: OrdMap<String, f64> = OrdMap::new();
    let mut reg_asum_map: OrdMap<String, f64> = OrdMap::new();
    for (ridx, cls_list) in reg_val_by_class_dense.iter().enumerate() {
        let rname = &reg_names[ridx];
        if rname.is_empty() {
            continue;
        }
        if reg_wsum[ridx] > 0.0 {
            reg_wsum_map.insert(rname.clone(), reg_wsum[ridx]);
            reg_asum_map.insert(rname.clone(), reg_asum[ridx]);
        }
        if !cls_list.is_empty() {
            let mut rmap = OrdMap::new();
            for &(cid, val) in cls_list {
                rmap.insert(class_names[cid as usize].clone(), val);
            }
            reg_val_by_class.insert(rname.clone(), rmap);
        }
    }

    sync_market_region_acc(db, &reg_wsum_map, &reg_asum_map);

    report.econ_cache.reg_val_by_class = reg_val_by_class;
    report.events_triggered = new_events.len();
    for ev in new_events {
        report.news.push(NewsEntry {
            category: ev.event_type.clone(),
            text_markup: ev.en.clone(),
            entity_ids: ev
                .data
                .get("province_id")
                .and_then(Value::as_str)
                .map(str::to_owned)
                .into_iter()
                .collect(),
        });
        let _ = log_bilingual(db, ev);
    }

    for (raw, &tot) in reg_totals.iter().enumerate() {
        if !reg_has_prov[raw] {
            continue;
        }
        if let Some(rid) = RegionId::from_u32(raw as u32)
            && let Some(reg) = db.regions.get_mut(rid)
        {
            reg.production = Some(json!(tot));
            let mut pv_map = Map::with_capacity(reg_val_by_good_dense[raw].len());
            for &(gid, val) in &reg_val_by_good_dense[raw] {
                if val > 0.0 {
                    pv_map.insert(good_names[gid as usize].clone(), json!(val));
                }
            }
            reg.production_value = Some(Value::Object(pv_map));
        }
    }

    super::buildings_halls::tally_halls(db);
    report
}

pub use super::provinces_season_steps::classify_good_class_id;
pub(crate) use super::provinces_season_steps::classify_good_class_ref;
