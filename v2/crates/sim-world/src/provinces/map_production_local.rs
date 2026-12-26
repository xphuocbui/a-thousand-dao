//! Split-weight cache (Trade Goods Formula A), Formula H2 settlement `place.local` production,
//! and `linh_mach_cu` reserve-drain mitigation extracted from `map_production.rs` (`<= 780` LOC).

use std::sync::OnceLock;

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, ProvinceId, RegionId, gmath};
use sim_data::records_world::HerbGroundEntry;
use sim_data::{DataVal, GameData, PlaceRecord};
use sim_state::WorldDb;

use super::great_projects::{STANDING_INTACT, cached_kind_spec_ref, h_red};
use super::map_production::{MapProductionConfig, MapProductionReport};

/// Interns good ID strings to dense `u16` indices for zero-alloc per-season accumulation.
pub(super) struct GoodInterner {
    names: Vec<String>,
    ids: OrdMap<String, u16>,
}

impl GoodInterner {
    pub(super) fn new() -> Self {
        Self {
            names: Vec::with_capacity(128),
            ids: OrdMap::new(),
        }
    }

    pub(super) fn intern(&mut self, good: &str) -> u16 {
        if let Some(&id) = self.ids.get(good) {
            return id;
        }
        let id = self.names.len() as u16;
        let owned = good.to_owned();
        self.names.push(owned.clone());
        self.ids.insert(owned, id);
        id
    }

    pub(super) fn name(&self, id: u16) -> &str {
        self.names[id as usize].as_str()
    }
}

pub(super) fn add_good_val_vec(
    target: &mut [Vec<(u16, f64)>],
    key: Option<u32>,
    good_id: u16,
    delta: f64,
) {
    let Some(k) = key.map(|v| v as usize).filter(|&i| i < target.len()) else {
        return;
    };
    let inner = &mut target[k];
    if let Some((_, prev)) = inner.iter_mut().find(|(g, _)| *g == good_id) {
        *prev += delta;
    } else {
        inner.push((good_id, delta));
    }
}

pub(super) fn write_good_map_if_changed(
    dst: &mut Option<Value>,
    list: &[(u16, f64)],
    interner: &GoodInterner,
) {
    let same = matches!(
        dst.as_ref(),
        Some(Value::Object(existing))
            if existing.len() == list.len()
                && list.iter().all(|&(gid, v)| {
                    v > 0.0
                        && existing
                            .get(interner.name(gid))
                            .and_then(Value::as_f64)
                            .is_some_and(|e| e.to_bits() == v.to_bits())
                })
    );
    if same {
        return;
    }
    let mut obj = Map::with_capacity(list.len());
    for &(gid, v) in list {
        if v > 0.0 {
            obj.insert(interner.name(gid).to_owned(), json!(v));
        }
    }
    *dst = Some(Value::Object(obj));
}

/// Flat 2D spatial lookup grid for settlement weights (falls back to `OrdMap` for huge bounds).
pub(super) struct SettleGrid {
    pts: Vec<(i64, i64, f64)>,
    reach: i64,
    min_bx: i64,
    max_bx: i64,
    min_by: i64,
    max_by: i64,
    grid_w: usize,
    use_dense: bool,
    dense_head: Vec<u32>,
    dense_next: Vec<u32>,
    cell_map: OrdMap<(i64, i64), Vec<usize>>,
}

impl SettleGrid {
    pub(super) fn build(db: &WorldDb, cfg: &MapProductionConfig, default_sw: f64) -> Self {
        let reach = cfg.settle_reach.max(1);
        let pts: Vec<(i64, i64, f64)> = db
            .places
            .iter()
            .filter_map(|(_, pl)| {
                if pl.hidden == Some(true) {
                    return None;
                }
                let kind = pl.kind.as_deref()?;
                let w = cfg.settle_w.get(kind).copied()?;
                if w <= default_sw {
                    return None;
                }
                let arr = pl.tile.as_ref()?.as_array()?;
                Some((arr.first()?.as_i64()?, arr.get(1)?.as_i64()?, w))
            })
            .collect();
        let (mut min_bx, mut max_bx, mut min_by, mut max_by) =
            (i64::MAX, i64::MIN, i64::MAX, i64::MIN);
        for &(sx, sy, _) in &pts {
            let bx = sx.div_euclid(reach);
            let by = sy.div_euclid(reach);
            min_bx = min_bx.min(bx);
            max_bx = max_bx.max(bx);
            min_by = min_by.min(by);
            max_by = max_by.max(by);
        }
        let grid_w = if min_bx <= max_bx {
            (max_bx - min_bx + 1) as usize
        } else {
            0
        };
        let grid_h = if min_by <= max_by {
            (max_by - min_by + 1) as usize
        } else {
            0
        };
        let use_dense = grid_w > 0 && grid_h > 0 && grid_w.saturating_mul(grid_h) <= 16_384;
        let mut dense_head = if use_dense {
            vec![u32::MAX; grid_w * grid_h]
        } else {
            Vec::new()
        };
        let mut dense_next = if use_dense {
            vec![u32::MAX; pts.len()]
        } else {
            Vec::new()
        };
        let mut cell_map: OrdMap<(i64, i64), Vec<usize>> = OrdMap::new();
        for (idx, &(sx, sy, _)) in pts.iter().enumerate() {
            let bx = sx.div_euclid(reach);
            let by = sy.div_euclid(reach);
            if use_dense {
                let cell = ((by - min_by) as usize) * grid_w + ((bx - min_bx) as usize);
                dense_next[idx] = dense_head[cell];
                dense_head[cell] = idx as u32;
            } else if let Some(bucket) = cell_map.get_mut(&(bx, by)) {
                bucket.push(idx);
            } else {
                cell_map.insert((bx, by), vec![idx]);
            }
        }
        Self {
            pts,
            reach,
            min_bx,
            max_bx,
            min_by,
            max_by,
            grid_w,
            use_dense,
            dense_head,
            dense_next,
            cell_map,
        }
    }

    pub(super) fn max_weight_near(&self, tile: Option<&Value>, mut settle_w: f64) -> f64 {
        let Some(arr) = tile.and_then(Value::as_array) else {
            return settle_w;
        };
        let (Some(qx), Some(qy)) = (
            arr.first().and_then(Value::as_i64),
            arr.get(1).and_then(Value::as_i64),
        ) else {
            return settle_w;
        };
        let bx = qx.div_euclid(self.reach);
        let by = qy.div_euclid(self.reach);
        for dx in -1..=1 {
            for dy in -1..=1 {
                let cx = bx + dx;
                let cy = by + dy;
                if self.use_dense {
                    if cx < self.min_bx || cx > self.max_bx || cy < self.min_by || cy > self.max_by
                    {
                        continue;
                    }
                    let cell =
                        ((cy - self.min_by) as usize) * self.grid_w + ((cx - self.min_bx) as usize);
                    let mut cur = self.dense_head[cell];
                    while cur != u32::MAX {
                        let (sx, sy, sw) = self.pts[cur as usize];
                        if (sx - qx).abs().max((sy - qy).abs()) <= self.reach && sw > settle_w {
                            settle_w = sw;
                        }
                        cur = self.dense_next[cur as usize];
                    }
                } else if let Some(bucket) = self.cell_map.get(&(cx, cy)) {
                    for &idx in bucket {
                        let (sx, sy, sw) = self.pts[idx];
                        if (sx - qx).abs().max((sy - qy).abs()) <= self.reach && sw > settle_w {
                            settle_w = sw;
                        }
                    }
                }
            }
        }
        settle_w
    }
}

/// Cached split weights for herb grounds, beast lairs, and multi-rarity `site_split` sites.
#[derive(Debug, Clone, Default)]
pub(super) struct SplitCache {
    pub(super) herb_rw: OrdMap<String, (i64, i64)>,
    pub(super) rare_kinds: Vec<String>,
    pub(super) beast_ws: Vec<(String, i64)>,
    pub(super) beast_total: i64,
    pub(super) site_split: OrdMap<String, (Vec<(String, i64)>, i64)>,
}

static SPLIT_CACHE: OnceLock<SplitCache> = OnceLock::new();

pub(super) fn init_split_cache_from_gd(gd: &GameData) {
    let omega = gd
        .map_resources
        .config
        .get("rarity_weight")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let rare_kinds: Vec<String> = gd
        .map_resources
        .config
        .get("rare_ground")
        .and_then(|rg| rg.get("kinds"))
        .and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_else(|| vec!["blessed_land".to_owned()]);
    let rare_min = gd
        .map_resources
        .config
        .get("rare_ground")
        .and_then(|rg| rg.get("rarity_min"))
        .and_then(DataVal::as_i64)
        .unwrap_or(4);
    let mut herb_rw = OrdMap::new();
    for (_, _, h) in gd.items_herbs.herbs.iter() {
        let r = i64::from(h.rarity.max(1));
        let norm = gmath::round(gmath::pow(omega, (r - 1) as f64) * 1_000_000.0).max(1.0) as i64;
        let bless = if r >= rare_min { 1_000_000 } else { norm };
        herb_rw.insert(h.id.clone(), (norm, bless));
    }
    let mut mat_rarity: OrdMap<String, i64> = OrdMap::new();
    for (_, _, m) in gd.items_materials.iter() {
        mat_rarity.insert(m.id.clone(), i64::from(m.rarity.max(1)));
    }
    let mut beast_ws: Vec<(String, i64)> = Vec::new();
    let mut beast_total = 0i64;
    if let Some(DataVal::Map(entries)) = gd.map_resources.config.get("resource_kind") {
        for (res_id, kv) in entries.iter() {
            if kv.as_str() == Some("beast") {
                let r = mat_rarity.get(res_id).copied().unwrap_or(1);
                let w =
                    gmath::round(gmath::pow(omega, (r - 1) as f64) * 1_000_000.0).max(1.0) as i64;
                beast_ws.push((res_id.clone(), w));
                beast_total += w;
            }
        }
    }
    beast_ws.sort_by(|a, b| a.0.cmp(&b.0));
    let mut site_split: OrdMap<String, (Vec<(String, i64)>, i64)> = OrdMap::new();
    if let Some(DataVal::Map(ss_map)) = gd.map_resources.config.get("site_split") {
        for (res_id, list_v) in ss_map.iter() {
            if let Some(items) = list_v.as_list() {
                let mut ws = Vec::new();
                let mut total = 0i64;
                for it in items {
                    if let Some(gid) = it.as_str() {
                        let r = mat_rarity.get(&gid.to_owned()).copied().unwrap_or(1);
                        let w = gmath::round(gmath::pow(omega, (r - 1) as f64) * 1_000_000.0)
                            .max(1.0) as i64;
                        ws.push((gid.to_owned(), w));
                        total += w;
                    }
                }
                if total > 0 {
                    site_split.insert(res_id.clone(), (ws, total));
                }
            }
        }
    }
    let _ = SPLIT_CACHE.set(SplitCache {
        herb_rw,
        rare_kinds,
        beast_ws,
        beast_total,
        site_split,
    });
}

pub(super) fn split_cache() -> &'static SplitCache {
    static EMPTY: OnceLock<SplitCache> = OnceLock::new();
    SPLIT_CACHE
        .get()
        .unwrap_or_else(|| EMPTY.get_or_init(SplitCache::default))
}

fn split_largest_remainder_str(
    ws: &[(String, i64)],
    total_w: i64,
    value: i64,
    out: &mut Vec<(usize, i64)>,
    rems: &mut Vec<(i128, usize)>,
) {
    out.clear();
    rems.clear();
    if value <= 0 || total_w <= 0 || ws.is_empty() {
        return;
    }
    let mut sum = 0i64;
    let tw = i128::from(total_w);
    let val = i128::from(value);
    for (idx, (_, w)) in ws.iter().enumerate() {
        let num = i128::from((*w).max(0)) * val;
        let q = (num / tw) as i64;
        let rem = num % tw;
        sum += q;
        out.push((idx, q));
        rems.push((rem, idx));
    }
    let left = (value - sum).max(0) as usize;
    if left > 0 {
        rems.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| ws[a.1].0.cmp(&ws[b.1].0)));
        for &(_, idx) in rems.iter().take(left) {
            out[idx].1 += 1;
        }
    }
    out.retain(|(_, v)| *v > 0);
}

pub(super) fn herb_weighted_fit_sum(grounds: &[HerbGroundEntry]) -> f64 {
    let sc = split_cache();
    grounds
        .iter()
        .map(|g| {
            let (nw, _) = sc
                .herb_rw
                .get(&g.herb)
                .copied()
                .unwrap_or((1_000_000, 1_000_000));
            g.fit.max(0.0) * (nw as f64) / 1_000_000.0
        })
        .sum()
}

pub(super) struct SplitScratch {
    pub(super) herb_ws: Vec<(usize, i64)>,
    pub(super) out: Vec<(usize, i64)>,
    pub(super) rems: Vec<(i128, usize)>,
}

impl SplitScratch {
    pub(super) fn new() -> Self {
        Self {
            herb_ws: Vec::with_capacity(8),
            out: Vec::with_capacity(8),
            rems: Vec::with_capacity(8),
        }
    }
}

pub(super) fn herb_split_into(
    grounds: &[HerbGroundEntry],
    value: i64,
    blessed: bool,
    scratch: &mut SplitScratch,
) {
    scratch.herb_ws.clear();
    scratch.out.clear();
    scratch.rems.clear();
    if value <= 0 || grounds.is_empty() {
        return;
    }
    let sc = split_cache();
    let mut total = 0i64;
    for (idx, g) in grounds.iter().enumerate() {
        let (nw, bw) = sc
            .herb_rw
            .get(&g.herb)
            .copied()
            .unwrap_or((1_000_000, 1_000_000));
        let rw = if blessed { bw } else { nw } as f64;
        let w = gmath::round(g.fit.max(0.0) * rw).max(0.0) as i64;
        scratch.herb_ws.push((idx, w));
        total += w;
    }
    if total <= 0 {
        return;
    }
    let mut sum = 0i64;
    let tw = i128::from(total);
    let val = i128::from(value);
    for (pos, &(g_idx, w)) in scratch.herb_ws.iter().enumerate() {
        let num = i128::from(w.max(0)) * val;
        let q = (num / tw) as i64;
        let rem = num % tw;
        sum += q;
        scratch.out.push((g_idx, q));
        scratch.rems.push((rem, pos));
    }
    let left = (value - sum).max(0) as usize;
    if left > 0 {
        scratch.rems.sort_by(|a, b| {
            b.0.cmp(&a.0).then_with(|| {
                grounds[scratch.out[a.1].0]
                    .herb
                    .cmp(&grounds[scratch.out[b.1].0].herb)
            })
        });
        for &(_, pos) in scratch.rems.iter().take(left) {
            scratch.out[pos].1 += 1;
        }
    }
    scratch.out.retain(|(_, v)| *v > 0);
}

pub(super) fn kind_split_slice(
    kind: &str,
    resource: &str,
    value: i64,
    scratch: &mut SplitScratch,
) -> Option<&'static [(String, i64)]> {
    scratch.out.clear();
    scratch.rems.clear();
    if value <= 0 {
        return None;
    }
    let sc = split_cache();
    if kind == "beast" && sc.beast_total > 0 {
        split_largest_remainder_str(
            &sc.beast_ws,
            sc.beast_total,
            value,
            &mut scratch.out,
            &mut scratch.rems,
        );
        return Some(sc.beast_ws.as_slice());
    }
    if let Some((ws, total)) = sc.site_split.get(resource)
        && *total > 0
    {
        split_largest_remainder_str(ws, *total, value, &mut scratch.out, &mut scratch.rems);
        return Some(ws.as_slice());
    }
    None
}

/// Returns `(drain_mult_by_province, exclude_site_kinds)` across intact completed `linh_mach_cu`
/// Great Projects (`map_production.gd:670`, `great_projects_perks.gd:491-505`).
pub(super) fn gp_reserve_drain_by_province(db: &WorldDb) -> (OrdMap<String, f64>, Vec<String>) {
    let mut out = OrdMap::new();
    let spec_opt = cached_kind_spec_ref("linh_mach_cu");
    let max_stages = spec_opt.map_or(5, |s| s.max_stages);
    let perk_opt = spec_opt.and_then(|s| s.perk.as_ref());
    let c_drain = perk_opt
        .and_then(|dv| dv.get("reserve_drain_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let mut excluded = perk_opt
        .and_then(|dv| dv.get("exclude_site_kinds"))
        .and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect::<Vec<_>>()
        })
        .unwrap_or_default();
    if excluded.is_empty() {
        excluded.push("linh_thach".to_owned());
    }
    for (_, rec) in db.great_projects.iter() {
        if rec.kind != "linh_mach_cu"
            || rec.province_id.is_empty()
            || rec.standing_state != STANDING_INTACT
            || rec.stage < max_stages
        {
            continue;
        }
        let mult = h_red((1 + rec.refinement.max(0)) as f64, c_drain);
        let entry = out.get(&rec.province_id).copied().unwrap_or(1.0);
        if mult < entry {
            out.insert(rec.province_id.clone(), mult);
        }
    }
    (out, excluded)
}

fn effective_base_density(place: &PlaceRecord) -> f64 {
    if let Some(ld) = place
        .qi
        .as_ref()
        .and_then(|q| q.get("land_density"))
        .and_then(Value::as_f64)
    {
        return ld.max(0.0);
    }
    place.density.unwrap_or(1.0).max(0.0)
}

pub(super) fn read_herb_site_mods(
    place: &PlaceRecord,
    cfg: &MapProductionConfig,
) -> (f64, f64, i64) {
    let mods = place
        .extras
        .get("herb_site_mods")
        .or_else(|| place.extras.get("herb_site"))
        .and_then(Value::as_object);
    let Some(obj) = mods else {
        return (1.0, 0.0, 0);
    };
    let s_f = gmath::clamp_f64(
        obj.get("scar").and_then(Value::as_f64).unwrap_or(1.0),
        0.0,
        cfg.scar_max,
    );
    let works_prod = obj.get("works_prod").and_then(Value::as_f64).unwrap_or(0.0);
    let spoils = obj.get("spoils").and_then(Value::as_i64).unwrap_or(0);
    (s_f, works_prod, spoils)
}

pub(super) fn tick_herb_site_spoils(place: &mut PlaceRecord) {
    for key in ["herb_site_mods", "herb_site"] {
        if let Some(obj) = place.extras.get_mut(key).and_then(Value::as_object_mut)
            && let Some(sp) = obj.get("spoils").and_then(Value::as_i64)
            && sp > 0
        {
            obj.insert("spoils".to_owned(), serde_json::json!(sp - 1));
            break;
        }
    }
}

pub(super) struct LocalStepAccum<'a> {
    pub(super) prov_own_values: &'a mut [Vec<(u16, f64)>],
    pub(super) reg_prod_values: &'a mut [Vec<(u16, f64)>],
    pub(super) interner: &'a mut GoodInterner,
    pub(super) scratch: &'a mut SplitScratch,
    pub(super) report: &'a mut MapProductionReport,
}

pub(super) fn step_place_local(
    place: &mut PlaceRecord,
    cfg: &MapProductionConfig,
    r_prices: [f64; 5],
    prov_opt: Option<ProvinceId>,
    rid_opt: Option<RegionId>,
    accum: &mut LocalStepAccum<'_>,
) {
    let base_d = effective_base_density(place);
    let Some(loc) = place.local.as_mut() else {
        return;
    };
    let pop = loc.pop.unwrap_or(0.0).max(0.0);
    let base_l = pop * base_d;
    let pi_herb = r_prices[0];
    let pi_ore = r_prices[1];
    let d_herb = gmath::clamp_f64(
        1.0 + cfg.demand_elasticity * (pi_herb - 1.0),
        cfg.demand_min,
        cfg.demand_max,
    );
    let d_ore = gmath::clamp_f64(
        1.0 + cfg.demand_elasticity * (pi_ore - 1.0),
        cfg.demand_min,
        cfg.demand_max,
    );

    let wsum = herb_weighted_fit_sum(&loc.herbs);
    let herb_val = gmath::floori(cfg.settlement_output.h_s * base_l * wsum * d_herb + 0.5).max(0);
    if herb_val > 0 && !loc.herbs.is_empty() {
        herb_split_into(&loc.herbs, herb_val, false, accum.scratch);
        let same = loc.last_herbs.len() == accum.scratch.out.len()
            && accum.scratch.out.iter().all(|&(g_idx, gval)| {
                loc.last_herbs.get(loc.herbs[g_idx].herb.as_str()).copied() == Some(gval)
            });
        if !same {
            loc.last_herbs.clear();
            for &(g_idx, gval) in &accum.scratch.out {
                loc.last_herbs.insert(loc.herbs[g_idx].herb.clone(), gval);
            }
        }
        for &(g_idx, gval) in &accum.scratch.out {
            let vf = gval as f64;
            let gid = accum.interner.intern(&loc.herbs[g_idx].herb);
            add_good_val_vec(
                accum.prov_own_values,
                prov_opt.map(ProvinceId::as_u32),
                gid,
                vf,
            );
            add_good_val_vec(
                accum.reg_prod_values,
                rid_opt.map(RegionId::as_u32),
                gid,
                vf,
            );
            accum.report.region_value_total += vf;
        }
    } else if !loc.last_herbs.is_empty() {
        loc.last_herbs.clear();
    }

    let s_top = loc.s_top.unwrap_or(0.0).max(0.0);
    let ore_val =
        gmath::floor(cfg.settlement_output.o_s * base_l * s_top / 100.0 * d_ore + 0.5).max(0.0);
    loc.last_ore = Some(ore_val);
    if ore_val > 0.0
        && let Some(ore_id) = loc.ore.as_deref().filter(|s| !s.is_empty())
    {
        let gid = accum.interner.intern(ore_id);
        add_good_val_vec(
            accum.prov_own_values,
            prov_opt.map(ProvinceId::as_u32),
            gid,
            ore_val,
        );
        add_good_val_vec(
            accum.reg_prod_values,
            rid_opt.map(RegionId::as_u32),
            gid,
            ore_val,
        );
        accum.report.region_value_total += ore_val;
    }
}
