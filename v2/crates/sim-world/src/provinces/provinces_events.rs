//! Province modifier ticking, seasonal event rolls, war/cover maps, and Spring population/region sync.
//!
//! Extracted from `provinces_season.rs` (`RC03-P1-16`) to keep each module under the 780-LOC budget.

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, OrdMap, PlaceId, ProvinceId, RegionId, gmath};
use sim_data::ProvinceRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use super::buildings::{
    building_config, building_upkeep_for_sites, try_normalize_buildings_map, visit_buildings,
};
use super::provinces_season::{ProvinceConfig, ProvinceEventKind};
use super::provinces_season_steps::GpShockMults;
use super::provinces_topo::hash_i64_64;
use crate::bilingual::{BilingualEvent, capitalize, split_label};
use crate::demographics::s2_people::fast_parse_region_id;

/// Returns `true` if `entry` represents a ruined or cancelled building.
pub(super) fn is_ruined(building: &Value) -> bool {
    building
        .get("ruined")
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || matches!(
            building.get("state").and_then(Value::as_str),
            Some("ruined" | "cancelled")
        )
}

/// Returns `true` if `entry` is an upkept building with `unpaid > 0` (excluded from `bld_infra`/`bld_cap`).
pub(super) fn is_unpaid_upkept(
    bkind: &str,
    entry: &Value,
    site_vals: &OrdMap<String, f64>,
) -> bool {
    let unpaid = entry.get("unpaid").and_then(Value::as_i64).unwrap_or(0);
    if unpaid <= 0 {
        return false;
    }
    let lv = entry.get("level").and_then(Value::as_i64).unwrap_or(0);
    if lv <= 0 {
        return false;
    }
    building_upkeep_for_sites(bkind, lv, site_vals) > 0.0
}

/// SSOT effective building level matching oracle `province_buildings.gd:486-492` (`RC16-3A-P1-06`):
/// preserves existing `level > 0` during `"building"` upgrades, returning `0` only when ruined,
/// cancelled, or an unpaid upkept building.
#[must_use]
pub(crate) fn effective_building_level(
    bkind: &str,
    entry: &Value,
    site_vals: &OrdMap<String, f64>,
) -> i64 {
    if is_ruined(entry) || is_unpaid_upkept(bkind, entry, site_vals) {
        return 0;
    }
    entry
        .get("level")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0)
}

/// Identifies regions whose active holder sect is at war (checks BOTH `s.wars` AND `s.relation == "war"`).
pub(super) fn build_reg_at_war(db: &WorldDb, max_rid: usize) -> Vec<bool> {
    let mut reg_at_war = vec![false; max_rid];
    for (rid, reg) in db.regions.iter() {
        let holder = reg.holder.as_ref().and_then(Value::as_str).unwrap_or("");
        let at_war = !holder.is_empty()
            && holder
                .parse::<sim_core::SectId>()
                .ok()
                .and_then(|sid| db.sects.get(sid))
                .is_some_and(|s| {
                    s.wars
                        .as_ref()
                        .and_then(Value::as_array)
                        .is_some_and(|w| !w.is_empty())
                        || s.relation
                            .as_ref()
                            .and_then(Value::as_object)
                            .is_some_and(|rels| rels.values().any(|v| v.as_str() == Some("war")))
                });
        let idx = rid.as_u32() as usize;
        if idx < reg_at_war.len() {
            reg_at_war[idx] = at_war;
        }
    }
    reg_at_war
}

/// Aggregates market `herb1`/`beast1` cover per region (v1 `provinces_events.gd:26-40`).
pub(super) fn build_reg_cover(db: &WorldDb, max_rid: usize) -> Vec<f64> {
    let mut reg_cover = vec![1.0_f64; max_rid];
    for (_, mkt) in db.markets.iter() {
        if !mkt.id.starts_with("mk:") {
            continue;
        }
        let cover = mkt
            .fields
            .get("classes")
            .and_then(Value::as_object)
            .and_then(|cls| {
                let mut sum = 0.0;
                let mut n = 0.0;
                for k in ["herb1", "beast1"] {
                    if let Some(c) = cls
                        .get(k)
                        .and_then(|e| e.get("cover"))
                        .and_then(Value::as_f64)
                    {
                        sum += c;
                        n += 1.0;
                    }
                }
                (n > 0.0).then_some(sum / n)
            })
            .unwrap_or(1.0);
        match mkt.fields.get("regions") {
            Some(Value::Array(regs)) => {
                for rv in regs {
                    if let Some(rid) = rv.as_str().and_then(fast_parse_region_id) {
                        let idx = rid.as_u32() as usize;
                        if idx < reg_cover.len() {
                            reg_cover[idx] = cover;
                        }
                    }
                }
            }
            Some(Value::Object(regs)) => {
                for rid_s in regs.keys() {
                    if let Some(rid) = fast_parse_region_id(rid_s) {
                        let idx = rid.as_u32() as usize;
                        if idx < reg_cover.len() {
                            reg_cover[idx] = cover;
                        }
                    }
                }
            }
            _ => {}
        }
    }
    reg_cover
}

/// Reads regional local demand per base kind (`reg.d_loc` primary SSOT per `RC16-3A-P1-07`,
/// falling back to market-scaled `d_r` only when `d_loc` is absent on legacy saves).
pub(super) fn build_reg_local_demand(db: &WorldDb, max_rid: usize) -> Vec<Option<[f64; 4]>> {
    let mut out = vec![None; max_rid];
    for (rid, reg) in db.regions.iter() {
        let Some(dl) = reg.d_loc.as_ref().and_then(Value::as_object) else {
            continue;
        };
        if dl.is_empty() {
            continue;
        }
        let sums = [
            dl.get("herb")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0),
            dl.get("ore")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0),
            dl.get("beast")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0),
            dl.get("special")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0),
        ];
        let idx = rid.as_u32() as usize;
        if idx < out.len() {
            out[idx] = Some(sums);
        }
    }
    for (_, mkt) in db.markets.iter() {
        if !mkt.id.starts_with("mk:") {
            continue;
        }
        let Some(regs) = mkt.fields.get("regions").and_then(Value::as_object) else {
            continue;
        };
        for (rid_s, rv) in regs {
            let Some(rid) = fast_parse_region_id(rid_s) else {
                continue;
            };
            let idx = rid.as_u32() as usize;
            if idx >= out.len() || out[idx].is_some() {
                continue;
            }
            let Some(dr) = rv.get("d_r").and_then(Value::as_object) else {
                continue;
            };
            let mut sums = [0.0_f64; 4];
            for (cid, val_v) in dr {
                let val = val_v.as_f64().unwrap_or(0.0).max(0.0);
                if cid.starts_with("herb") {
                    sums[0] += val;
                } else if cid.starts_with("ore") {
                    sums[1] += val;
                } else if cid.starts_with("beast") {
                    sums[2] += val;
                } else if cid.starts_with("special") {
                    sums[3] += val;
                }
            }
            out[idx] = Some(sums);
        }
    }
    out
}

/// Output of ticking existing modifiers and rolling new seasonal events for one province.
#[derive(Debug, Clone)]
pub(super) struct ModRollOutcome {
    pub prod_mods: Vec<(String, f64, bool)>,
    pub cap_mod_mult: f64,
    pub infra_mod_mult: f64,
    pub has_tide: bool,
    pub has_event_mod: bool,
    pub bldg_ruined: bool,
    /// Newly triggered Great Project disaster shock causes on onset (`"beast_tide"`, `"war_raid"`).
    pub onset_shocks: Vec<&'static str>,
}

/// Context passed into [`tick_and_roll_modifiers`].
pub(super) struct ModRollCtx<'a> {
    pub(super) cfg: &'a ProvinceConfig,
    pub(super) abs_s: i64,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) seed_str: &'a str,
}

/// Ages active modifiers (writing canonical `"seasons"` and `"event"`, while reading legacy
/// `"seasons_left"` and `"kind"`, preserving permanent modifiers with `seasons < 0`), then rolls
/// new seasonal province events (`blight`, `raid`, `beast_tide`).
pub(super) fn tick_and_roll_modifiers(
    prov: &mut ProvinceRecord,
    ctx: &ModRollCtx<'_>,
    gp_shock: GpShockMults,
    site_vals: &OrdMap<String, f64>,
    new_events: &mut Vec<BilingualEvent>,
) -> ModRollOutcome {
    let cfg = ctx.cfg;
    let abs_s = ctx.abs_s;
    let year = ctx.year;
    let season = ctx.season;
    let seed_str = ctx.seed_str;
    let mut prod_mods: Vec<(String, f64, bool)> = Vec::new();
    let mut cap_inc = 0.0_f64;
    let mut cap_more = 1.0_f64;
    let mut infra_inc = 0.0_f64;
    let mut infra_more = 1.0_f64;
    let mut active_mods = match prov.modifiers.take() {
        Some(Value::Array(mut arr)) if !arr.is_empty() => {
            arr.retain_mut(|mv| {
                let Some(m_obj) = mv.as_object_mut() else {
                    return false;
                };
                // Read canonical `"seasons"` (fallback legacy `"seasons_left"`; absent means permanent `-1`).
                let left = m_obj
                    .get("seasons")
                    .or_else(|| m_obj.get("seasons_left"))
                    .and_then(Value::as_i64)
                    .unwrap_or(-1);
                if left == 0 || left == 1 {
                    return false;
                }
                if left > 1 {
                    m_obj.insert("seasons".to_owned(), json!(left - 1));
                    m_obj.remove("seasons_left");
                }
                // Copy legacy `"kind"` to `"event"` only when it names an event (never `"inc"`/`"more"`).
                if !m_obj.contains_key("event")
                    && let Some(k) = m_obj
                        .get("kind")
                        .and_then(Value::as_str)
                        .filter(|k| !matches!(*k, "inc" | "more"))
                {
                    m_obj.insert("event".to_owned(), Value::String(k.to_owned()));
                }
                let stat = m_obj.get("stat").and_then(Value::as_str).unwrap_or("");
                let val = m_obj.get("value").and_then(Value::as_f64).unwrap_or(0.0);
                let is_more = m_obj.get("kind").and_then(Value::as_str) == Some("more");
                if stat == "production" {
                    let scope = m_obj.get("scope").and_then(Value::as_str).unwrap_or("");
                    prod_mods.push((scope.to_owned(), val, is_more));
                } else if stat == "capacity" {
                    if is_more {
                        cap_more *= (1.0 + val).max(0.0);
                    } else {
                        cap_inc += val;
                    }
                } else if stat == "infra" {
                    if is_more {
                        infra_more *= (1.0 + val).max(0.0);
                    } else {
                        infra_inc += val;
                    }
                }
                true
            });
            arr
        }
        _ => Vec::new(),
    };

    let is_set = prov.kind.as_deref() == Some("settlement");
    let mut wall_lv = 0.0_f64;
    visit_buildings(prov.buildings.as_ref(), |_, k, w| {
        if k == "warding_wall" {
            wall_lv += effective_building_level(k, w, site_vals) as f64;
        }
    });
    let mut onset_shocks: Vec<&'static str> = Vec::new();
    let mut bldg_ruined = false;

    fn ev_name_of(m: &Value) -> &str {
        m.get("event")
            .or_else(|| {
                m.get("kind")
                    .filter(|v| !matches!(v.as_str(), Some("inc" | "more")))
            })
            .and_then(Value::as_str)
            .unwrap_or("")
    }

    for (ekind, ecfg) in cfg.events.kinds.iter() {
        if ecfg.where_kind == "settlement" && !is_set {
            continue;
        }
        if active_mods.iter().any(|m| ev_name_of(m) == ekind.as_str()) {
            continue;
        }
        let mut h = sim_core::rng::FNV1A_64_OFFSET_BASIS;
        h = sim_core::rng::fnv1a_64_continue(h, b"prov_ev:");
        h = sim_core::rng::fnv1a_64_continue(h, seed_str.as_bytes());
        h = sim_core::rng::fnv1a_64_continue(h, b":");
        h = sim_core::rng::fnv1a_64_continue(h, prov.id.as_bytes());
        h = sim_core::rng::fnv1a_64_continue(h, b":");
        h = sim_core::rng::fnv1a_64_continue(h, ekind.as_bytes());
        h = sim_core::rng::fnv1a_64_continue(h, b":");
        h = hash_i64_64(h, abs_s);
        let mut local_rng = GodotPcg32::from_seed(h);
        if (local_rng.randf() as f64) < ecfg.chance {
            let gp_mult = match ekind.as_str() {
                "raid" | "beast_tide" => gp_shock.raid_or_tide,
                "blight" => gp_shock.blight,
                _ => 1.0,
            };
            let soften = (1.0 / (1.0 + ecfg.wall_soften * wall_lv)) * gp_mult;
            let eff_val = ecfg.value * soften;
            if ekind == "beast_tide" {
                onset_shocks.push("beast_tide");
            } else if ekind == "raid" {
                onset_shocks.push("war_raid");
            }
            active_mods.push(json!({
                "event": ekind,
                "stat": ecfg.stat,
                "scope": ecfg.scope,
                "kind": "inc",
                "value": eff_val,
                "seasons": ecfg.seasons,
                "source": ecfg.source,
            }));
            if ecfg.stat == "production" {
                prod_mods.push((ecfg.scope.clone(), eff_val, false));
            } else if ecfg.stat == "capacity" {
                cap_inc += eff_val;
            } else if ecfg.stat == "infra" {
                infra_inc += eff_val;
            }
            if ecfg.ruin_chance > 0.0
                && (local_rng.randf() as f64) < ecfg.ruin_chance * soften
                && let Some(bmap) = try_normalize_buildings_map(&mut prov.buildings)
            {
                let mut cands: Vec<String> = bmap
                    .iter()
                    .filter(|(k, v)| {
                        let kind = v
                            .get("kind")
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                            .unwrap_or(k.as_str());
                        if kind == "warding_wall" {
                            return false;
                        }
                        match v.get("state").and_then(Value::as_str) {
                            Some("active") => !is_ruined(v),
                            None => !is_ruined(v),
                            _ => false,
                        }
                    })
                    .map(|(k, _)| k.clone())
                    .collect();
                cands.sort();
                if !cands.is_empty() {
                    let pick = &cands[(local_rng.next_u32() as usize) % cands.len()];
                    if let Some(bobj) = bmap.get_mut(pick).and_then(Value::as_object_mut) {
                        bobj.insert("ruined".to_owned(), Value::Bool(true));
                        bobj.insert("state".to_owned(), Value::String("ruined".to_owned()));
                        bldg_ruined = true;
                    }
                }
            }
            if cfg.events.log {
                let (en, vi) = province_event_text(ekind, ecfg, &prov.name);
                let mut data = Map::new();
                data.insert("province_id".to_owned(), json!(prov.id));
                data.insert("event".to_owned(), json!(ekind));
                data.insert("value".to_owned(), json!(eff_val));
                new_events.push(BilingualEvent {
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: format!("province_{ekind}"),
                    en,
                    vi,
                    data,
                    news: true,
                    ..BilingualEvent::default()
                });
            }
        }
    }

    let cap_mod_mult = (1.0 + cap_inc).max(0.0) * cap_more;
    let infra_mod_mult = (1.0 + infra_inc).max(0.0) * infra_more;
    let has_tide = active_mods.iter().any(|m| ev_name_of(m) == "beast_tide");
    let has_event_mod = active_mods.iter().any(|m| !ev_name_of(m).is_empty());
    prov.modifiers = Some(Value::Array(active_mods));

    ModRollOutcome {
        prod_mods,
        cap_mod_mult,
        infra_mod_mult,
        has_tide,
        has_event_mod,
        bldg_ruined,
        onset_shocks,
    }
}

/// Annual Spring population update (`F3`), scaling settlement `place.local.pop` by `P / P0`
/// and recomputing `region.pop_units` across every region (`RC03-P1-16`).
pub(super) struct SpringPopCtx<'a> {
    pub(super) reg_cover: &'a [f64],
    pub(super) reg_at_war: &'a [bool],
    pub(super) cap_mult_by_pid: &'a [f64],
    pub(super) tide_by_pid: &'a [bool],
    pub(super) gp_cap_b: &'a [f64],
    pub(super) site_vals_by_pid: &'a [Option<OrdMap<String, f64>>],
    pub(super) prov_rid: &'a [u32],
    pub(super) max_rid: usize,
}

pub(super) fn update_spring_population(
    db: &mut WorldDb,
    prov_ids: &[ProvinceId],
    cfg: &ProvinceConfig,
    ctx: &SpringPopCtx<'_>,
) {
    let reg_cover = ctx.reg_cover;
    let reg_at_war = ctx.reg_at_war;
    let cap_mult_by_pid = ctx.cap_mult_by_pid;
    let tide_by_pid = ctx.tide_by_pid;
    let gp_cap_b = ctx.gp_cap_b;
    let bld_defs = &building_config().kinds;
    let empty_sv = OrdMap::new();
    let mut place_scales: Vec<(PlaceId, f64)> = Vec::new();
    let mut reg_pops = vec![0.0_f64; ctx.max_rid];

    for &pid in prov_ids {
        let Some(prov) = db.provinces.get_mut(pid) else {
            continue;
        };
        if prov.kind.as_deref() != Some("settlement") {
            continue;
        }
        let pidx = pid.as_u32() as usize;
        let ridx = ctx.prov_rid.get(pidx).copied().unwrap_or(0) as usize;
        let p0 = prov
            .p0
            .as_ref()
            .and_then(|v| {
                v.as_f64()
                    .or_else(|| v.get("population").and_then(Value::as_f64))
            })
            .or(prov.population)
            .unwrap_or(1.0)
            .max(1.0);
        if prov.p0.is_none() {
            prov.p0 = Some(json!(p0));
        }
        let cur_p = prov.population.unwrap_or(p0).max(0.0);
        let sv_ref = ctx
            .site_vals_by_pid
            .get(pidx)
            .and_then(Option::as_ref)
            .unwrap_or(&empty_sv);
        let mut bld_cap = 0.0_f64;
        visit_buildings(prov.buildings.as_ref(), |_, bkind, entry| {
            if !is_ruined(entry) && !is_unpaid_upkept(bkind, entry, sv_ref) {
                let per_lv = bld_defs
                    .get(bkind)
                    .map(|d| d.cap_b)
                    .or_else(|| entry.get("cap_b").and_then(Value::as_f64))
                    .unwrap_or(0.0);
                bld_cap +=
                    per_lv * (entry.get("level").and_then(Value::as_i64).unwrap_or(0) as f64);
            }
        });
        let cap_mod_mult = cap_mult_by_pid.get(pidx).copied().unwrap_or(1.0);
        let has_tide = tide_by_pid.get(pidx).copied().unwrap_or(false);
        let gp_cap = gp_cap_b.get(pidx).copied().unwrap_or(0.0);
        let cap = p0 * (1.0 + cfg.population.cap0 + bld_cap + gp_cap) * cap_mod_mult;
        let cover = reg_cover.get(ridx).copied().unwrap_or(1.0);
        let at_war = reg_at_war.get(ridx).copied().unwrap_or(false) || has_tide;
        let mut next_p = cur_p;
        if cover < cfg.population.famine_cover {
            let fam_den = cfg.population.famine_cover.max(1e-6);
            next_p *= 1.0 - cfg.population.f_fam * (1.0 - cover / fam_den);
        } else if !at_war {
            next_p += cfg.population.g * cur_p * (1.0 - cur_p / cap.max(1.0));
        }
        if at_war {
            next_p *= 1.0 - cfg.population.f_war;
        }
        let lo = cfg.population.pop_floor * p0;
        let hi = cap.max(cur_p * (1.0 - cfg.population.f_fam));
        let final_p = gmath::clamp_f64(next_p, lo, hi.max(lo));
        prov.capacity = Some(cap);
        prov.population = Some(final_p);
        let ratio = if p0 > 0.0 { final_p / p0 } else { 1.0 };
        for pl_s in &prov.places {
            if let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", pl_s) {
                place_scales.push((pl_id, ratio));
            }
        }
        if ridx < reg_pops.len() {
            reg_pops[ridx] += final_p;
        }
    }

    for (pl_id, ratio) in place_scales {
        if let Some(pl) = db.places.get_mut(pl_id)
            && let Some(loc) = pl.local.as_mut()
        {
            let pop0 = match loc.pop0 {
                Some(v) => v,
                None => {
                    let cur = loc.pop.unwrap_or(0.0);
                    loc.pop0 = Some(cur);
                    cur
                }
            };
            loc.pop = Some(gmath::snappedf(pop0 * ratio, 0.001));
        }
    }

    let reg_ids: Vec<RegionId> = db.regions.iter().map(|(id, _)| id).collect();
    for rid in reg_ids {
        if let Some(reg) = db.regions.get_mut(rid) {
            let pop_u = reg_pops.get(rid.as_u32() as usize).copied().unwrap_or(0.0);
            reg.pop_units = Some(pop_u);
        }
    }
}

/// Province event news as `(English, Vietnamese)`.
fn province_event_text(kind: &str, cfg: &ProvinceEventKind, name: &str) -> (String, String) {
    let (label_en, label_vi) = split_label(&cfg.source);
    let en = match kind {
        "blight" => format!("Blight sweeps through {name}."),
        "raid" => format!("Raiders strike {name}."),
        "beast_tide" => format!("A beast tide breaks over {name}."),
        _ => format!("{} strikes {name}.", capitalize(&label_en)),
    };
    let vi = if cfg.news.contains("%s") {
        cfg.news.replace(" (%s)", "").replacen("%s", name, 1)
    } else {
        format!("{} ở {name}.", capitalize(&label_vi))
    };
    (en, vi)
}
