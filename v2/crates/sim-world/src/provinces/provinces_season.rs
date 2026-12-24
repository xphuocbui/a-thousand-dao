//! Seasonal province dynamics (`S6_provinces`).
//!
//! Mirrors `src/gameplay/world/provinces_season.gd` and `assets/data/provinces.json`:
//! - wilderness-to-settlement BFS output propagation within `wild_hops`
//! - infrastructure, access score, and under-connected state tracking
//! - annual Spring population dynamics (F3)
//! - keyed seasonal province events (`blight`, `raid`, `beast_tide`) with zero `session.rng` draws.

use std::collections::VecDeque;
use std::sync::{Arc, Mutex, OnceLock};

use serde::Deserialize;
use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, OrdMap, ProvinceId, RegionId, gmath};
use sim_data::{EventRecord, GameData};
use sim_state::{WorldDb, parse_prefixed_id};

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

struct CachedProvTopo {
    sig: u64,
    max_pid: usize,
    is_settlement: Vec<bool>,
    wild_hits: Vec<Vec<ProvinceId>>,
}

static PROV_TOPO_CACHE: Mutex<Option<Arc<CachedProvTopo>>> = Mutex::new(None);

fn province_topo_sig(db: &WorldDb, max_hops: usize) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    let mix = |h: &mut u64, v: u64| {
        *h ^= v;
        *h = h.wrapping_mul(0x0000_0100_0000_01b3);
    };
    mix(&mut h, db.provinces.len() as u64);
    mix(&mut h, u64::from(db.provinces.next_id()));
    mix(&mut h, max_hops as u64);
    for (pid, prov) in db.provinces.iter() {
        mix(&mut h, u64::from(pid.as_u32()));
        mix(
            &mut h,
            u64::from(prov.kind.as_deref() == Some("settlement")),
        );
        mix(&mut h, prov.neighbours.len() as u64);
        for b in prov.region_id.as_bytes() {
            mix(&mut h, u64::from(*b));
        }
    }
    h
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
    let sig = province_topo_sig(db, cfg.wild_hops);
    let mut prov_ids = Vec::with_capacity(db.provinces.len());
    let mut own_vals: Vec<Option<Vec<(String, f64)>>> = vec![None; max_pid];
    for (pid, prov) in db.provinces.iter() {
        let idx = pid.as_u32() as usize;
        prov_ids.push(pid);
        if let Some(obj) = prov.own_value.as_ref().and_then(Value::as_object)
            && !obj.is_empty()
        {
            let mut ov = Vec::with_capacity(obj.len());
            for (k, v) in obj {
                if let Some(f) = v.as_f64()
                    && f > 0.0
                {
                    ov.push((k.clone(), f));
                }
            }
            if !ov.is_empty() {
                own_vals[idx] = Some(ov);
            }
        }
    }

    let cached_hit: Option<Arc<CachedProvTopo>> = PROV_TOPO_CACHE.lock().ok().and_then(|g| {
        g.as_ref()
            .filter(|c| c.sig == sig && c.max_pid == max_pid)
            .cloned()
    });
    let topo = if let Some(hit) = cached_hit {
        hit
    } else {
        let mut adj: Vec<Vec<ProvinceId>> = vec![Vec::new(); max_pid];
        let mut reg_of: Vec<u32> = vec![0; max_pid];
        let mut is_set: Vec<bool> = vec![false; max_pid];
        for (pid, prov) in db.provinces.iter() {
            let idx = pid.as_u32() as usize;
            reg_of[idx] =
                parse_prefixed_id::<RegionId>("r", &prov.region_id).map_or(0, |r| r.as_u32());
            is_set[idx] = prov.kind.as_deref() == Some("settlement");
            let neigh = &mut adj[idx];
            neigh.reserve(prov.neighbours.len());
            for entry in &prov.neighbours {
                if let Some(nid) = parse_prefixed_id::<ProvinceId>("v", &entry.province) {
                    neigh.push(nid);
                }
            }
        }
        let mut w_hits: Vec<Vec<ProvinceId>> = vec![Vec::new(); max_pid];
        let mut visited_gen: Vec<u32> = vec![0; max_pid];
        let mut bfs_gen: u32 = 0;
        let mut bfs_queue: VecDeque<(ProvinceId, usize)> = VecDeque::with_capacity(64);
        let mut bfs_hits: Vec<ProvinceId> = Vec::with_capacity(8);
        for &wpid in &prov_ids {
            let widx = wpid.as_u32() as usize;
            if is_set[widx] {
                continue;
            }
            bfs_gen = bfs_gen.wrapping_add(1);
            if bfs_gen == 0 {
                visited_gen.fill(0);
                bfs_gen = 1;
            }
            bfs_nearest_settlements(BfsSettlementCtx {
                start: wpid,
                region_id: reg_of[widx],
                max_hops: cfg.wild_hops,
                adj: &adj,
                reg_of: &reg_of,
                is_settlement: &is_set,
                visited_gen: &mut visited_gen,
                bfs_gen,
                queue: &mut bfs_queue,
                hits: &mut bfs_hits,
            });
            if !bfs_hits.is_empty() {
                w_hits[widx] = bfs_hits.clone();
            }
        }
        let built = Arc::new(CachedProvTopo {
            sig,
            max_pid,
            is_settlement: is_set,
            wild_hits: w_hits,
        });
        if let Ok(mut g) = PROV_TOPO_CACHE.lock() {
            *g = Some(Arc::clone(&built));
        }
        built
    };
    let is_settlement = &topo.is_settlement;
    let wild_hits = &topo.wild_hits;

    // Propagate wilderness output to nearest settlement provinces using cached BFS hits.
    let mut prod_vals: Vec<Vec<(String, f64)>> = vec![Vec::new(); max_pid];
    for &pid in &prov_ids {
        let idx = pid.as_u32() as usize;
        if is_settlement[idx]
            && let Some(ov) = own_vals[idx].as_ref()
        {
            prod_vals[idx].extend(ov.iter().map(|(k, v)| (k.clone(), *v)));
        }
    }
    for &wpid in &prov_ids {
        let widx = wpid.as_u32() as usize;
        if is_settlement[widx] {
            continue;
        }
        let Some(w_ov) = own_vals[widx].as_ref() else {
            continue;
        };
        let hits = &wild_hits[widx];
        if hits.is_empty() {
            continue;
        }
        let share = 1.0 / (hits.len() as f64);
        for &tpid in hits {
            let tidx = tpid.as_u32() as usize;
            let dst = &mut prod_vals[tidx];
            for (good, val) in w_ov {
                if let Some((_, cur)) = dst.iter_mut().find(|(g, _)| g == good) {
                    *cur += *val * share;
                } else {
                    dst.push((good.clone(), *val * share));
                }
            }
        }
    }

    // Identify regions whose holder is currently at war (for population F3 safety check).
    let mut reg_at_war: OrdMap<String, bool> = OrdMap::new();
    for (_, reg) in db.regions.iter() {
        let holder = reg.holder.as_ref().and_then(Value::as_str).unwrap_or("");
        let at_war = !holder.is_empty()
            && holder
                .parse::<sim_core::SectId>()
                .ok()
                .and_then(|sid| db.sects.get(sid))
                .and_then(|s| s.relation.as_ref())
                .and_then(Value::as_object)
                .is_some_and(|rels| rels.values().any(|v| v.as_str() == Some("war")));
        reg_at_war.insert(reg.id.clone(), at_war);
    }

    // Aggregate market herb/beast fill for Spring famine check.
    let mut reg_cover: OrdMap<String, f64> = OrdMap::new();
    for (_, mkt) in db.markets.iter() {
        if !mkt.id.starts_with("mk:") {
            continue;
        }
        let cover = mkt
            .fields
            .get("fill")
            .and_then(Value::as_array)
            .and_then(|arr| {
                if arr.is_empty() {
                    None
                } else {
                    let s: f64 = arr.iter().filter_map(Value::as_f64).sum();
                    Some(s / (arr.len() as f64))
                }
            })
            .unwrap_or(1.0);
        match mkt.fields.get("regions") {
            Some(Value::Array(regs)) => {
                for rv in regs {
                    if let Some(rid) = rv.as_str() {
                        reg_cover.insert(rid.to_owned(), cover);
                    }
                }
            }
            Some(Value::Object(regs)) => {
                for rid in regs.keys() {
                    reg_cover.insert(rid.clone(), cover);
                }
            }
            _ => {}
        }
    }

    let abs_s = i64::from(year) * 4 + i64::from(season);
    let mut new_events: Vec<(ProvinceId, String, EventRecord, NewsEntry)> = Vec::new();
    let mut reg_val_by_class: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();

    for &pid in &prov_ids {
        let Some(prov) = db.provinces.get_mut(pid) else {
            continue;
        };
        report.provinces_updated += 1;

        // Decay expired province modifiers in place without unnecessary clones.
        let mut prod_mod_mult = 1.0;
        let mut cap_mod_mult = 1.0;
        let mut active_mods = match prov.modifiers.take() {
            Some(Value::Array(mut arr)) if !arr.is_empty() => {
                arr.retain_mut(|mv| {
                    let Some(m_obj) = mv.as_object_mut() else {
                        return false;
                    };
                    let left = m_obj
                        .get("seasons_left")
                        .and_then(Value::as_i64)
                        .unwrap_or(0);
                    if left <= 1 {
                        return false;
                    }
                    m_obj.insert("seasons_left".to_owned(), json!(left - 1));
                    let stat = m_obj.get("stat").and_then(Value::as_str).unwrap_or("");
                    let val = m_obj.get("value").and_then(Value::as_f64).unwrap_or(0.0);
                    if stat == "production" {
                        prod_mod_mult = (prod_mod_mult + val).max(0.1);
                    } else if stat == "capacity" {
                        cap_mod_mult = (cap_mod_mult + val).max(0.1);
                    }
                    true
                });
                arr
            }
            _ => Vec::new(),
        };

        // Keyed seasonal province events (blight, raid, beast_tide).
        let is_set = prov.kind.as_deref() == Some("settlement");
        let wall_lv = prov
            .buildings
            .as_ref()
            .and_then(|b| b.get("warding_wall"))
            .and_then(|w| w.get("level"))
            .and_then(Value::as_i64)
            .unwrap_or(0) as f64;
        for (ekind, ecfg) in cfg.events.kinds.iter() {
            if ecfg.where_kind == "settlement" && !is_set {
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
                let soften = 1.0 / (1.0 + ecfg.wall_soften * wall_lv);
                let eff_val = ecfg.value * soften;
                active_mods.push(json!({
                    "kind": ekind,
                    "stat": ecfg.stat,
                    "scope": ecfg.scope,
                    "value": eff_val,
                    "seasons_left": ecfg.seasons,
                    "source": ecfg.source,
                }));
                if ecfg.stat == "production" {
                    prod_mod_mult = (prod_mod_mult + eff_val).max(0.1);
                }
                if ecfg.ruin_chance > 0.0
                    && (local_rng.randf() as f64) < ecfg.ruin_chance
                    && let Some(blds) = prov.buildings.as_mut().and_then(Value::as_object_mut)
                    && let Some((_, bv)) = blds
                        .iter_mut()
                        .find(|(_, v)| !v.get("ruined").and_then(Value::as_bool).unwrap_or(false))
                    && let Some(bobj) = bv.as_object_mut()
                {
                    bobj.insert("ruined".to_owned(), Value::Bool(true));
                }
                if cfg.events.log {
                    let msg =
                        ecfg.news
                            .replacen("%s", &prov.name, 1)
                            .replacen("%s", &ecfg.source, 1);
                    let ev_type = format!("province_{ekind}");
                    new_events.push((
                        pid,
                        prov.id.clone(),
                        EventRecord {
                            year: i64::from(year),
                            season: i64::from(season),
                            event_type: Some(ev_type.clone()),
                            text: msg.clone(),
                            news: Some(true),
                            data: Some(json!({
                                "province_id": prov.id,
                                "kind": ekind,
                                "value": eff_val,
                            })),
                            ..EventRecord::default()
                        },
                        NewsEntry {
                            category: ev_type,
                            text_markup: msg,
                            entity_ids: vec![prov.id.clone()],
                        },
                    ));
                }
            }
        }
        prov.modifiers = Some(Value::Array(active_mods));

        // Infrastructure & access (F6).
        let seat_kind = prov.seat_kind.as_deref().unwrap_or("village");
        let infra0 = cfg
            .access
            .infra0
            .get(&seat_kind.to_owned())
            .copied()
            .unwrap_or(100.0);
        let river_n = prov.river_tiles.unwrap_or(0).clamp(0, cfg.access.river_cap) as f64;
        let road_n = prov.road_tiles.unwrap_or(0).max(0) as f64;
        let bld_infra = prov
            .buildings
            .as_ref()
            .and_then(Value::as_object)
            .map_or(0.0, |b| {
                b.values()
                    .map(|entry| {
                        entry.get("infra").and_then(Value::as_f64).unwrap_or(0.0)
                            * (entry.get("level").and_then(Value::as_i64).unwrap_or(0) as f64)
                    })
                    .sum()
            });
        let infra =
            (infra0 + road_n * cfg.access.i_road + river_n * cfg.access.i_river + bld_infra)
                .max(1.0);
        prov.infra_old = prov.infra;
        prov.infra = Some(infra);

        let mut total_prod = 0.0;
        let mut pval_obj = Map::new();
        for (g, v) in &prod_vals[pid.as_u32() as usize] {
            let adj_v = (*v * prod_mod_mult).max(0.0);
            if adj_v > 0.0 {
                pval_obj.insert(g.clone(), json!(adj_v));
                total_prod += adj_v;
                let cls = classify_good_class_id(g);
                if let Some(rmap) = reg_val_by_class.get_mut(&prov.region_id) {
                    let prev = rmap.get(&cls).copied().unwrap_or(0.0);
                    rmap.insert(cls, prev + adj_v);
                } else {
                    let mut rmap = OrdMap::new();
                    rmap.insert(cls, adj_v);
                    reg_val_by_class.insert(prov.region_id.clone(), rmap);
                }
            }
        }
        prov.production_value = Some(Value::Object(pval_obj));
        prov.production_total = Some(total_prod);

        let usage_ratio = total_prod / infra;
        let access = gmath::clamp_f64(
            (1.0 / (1.0 + usage_ratio * 0.1)).max(cfg.access.start_access_min * 0.5),
            0.1,
            1.0,
        );
        prov.access = Some(access);
        let strained = access < cfg.events.strained_access;
        if let Some(Value::Object(states_obj)) = prov.states.as_mut() {
            if strained {
                if states_obj.get("under_connected").and_then(Value::as_bool) != Some(true) {
                    states_obj.insert("under_connected".to_owned(), Value::Bool(true));
                }
            } else if states_obj.contains_key("under_connected") {
                states_obj.remove("under_connected");
            }
        } else if strained {
            let mut states_obj = Map::new();
            states_obj.insert("under_connected".to_owned(), Value::Bool(true));
            prov.states = Some(Value::Object(states_obj));
        }

        // Spring annual population growth / famine / war update (F3).
        if season == 0 && is_set {
            let p0 = prov
                .p0
                .as_ref()
                .and_then(|v| v.get("population").and_then(Value::as_f64))
                .or(prov.population)
                .unwrap_or(1.0)
                .max(1.0);
            let cur_p = prov.population.unwrap_or(p0).max(0.0);
            let bld_cap = prov
                .buildings
                .as_ref()
                .and_then(Value::as_object)
                .map_or(0.0, |b| {
                    b.values()
                        .map(|entry| {
                            entry.get("cap_b").and_then(Value::as_f64).unwrap_or(0.0)
                                * (entry.get("level").and_then(Value::as_i64).unwrap_or(0) as f64)
                        })
                        .sum()
                });
            let cap = p0 * (1.0 + cfg.population.cap0 + bld_cap) * cap_mod_mult;
            let cover = reg_cover.get(&prov.region_id).copied().unwrap_or(1.0);
            let at_war = reg_at_war.get(&prov.region_id).copied().unwrap_or(false);
            let mut next_p = cur_p;
            if cover >= cfg.population.famine_cover && !at_war {
                next_p += cfg.population.g * cur_p * (1.0 - cur_p / cap.max(1.0));
            } else {
                if cover < cfg.population.famine_cover {
                    next_p *=
                        1.0 - cfg.population.f_fam * (1.0 - cover / cfg.population.famine_cover);
                }
                if at_war {
                    next_p *= 1.0 - cfg.population.f_war;
                }
            }
            let lo = cfg.population.pop_floor * p0;
            let hi = cap.max(cur_p * (1.0 - cfg.population.f_fam));
            prov.capacity = Some(cap);
            prov.population = Some(gmath::clamp_f64(next_p, lo, hi.max(lo)));
        }

        report.econ_cache.prod_total.insert(pid, total_prod);
        report.econ_cache.access.insert(pid, access);
    }

    report.econ_cache.reg_val_by_class = reg_val_by_class;
    report.events_triggered = new_events.len();
    for (_pid, _prov_str, mut ev, news) in new_events {
        let eid_raw = db.alloc_id("events");
        if let Some(eid) = sim_core::EventId::from_u32(eid_raw) {
            ev.id = eid.to_string();
            db.upsert_event(eid, ev);
        }
        report.news.push(news);
    }

    // Recompute region production totals for convenience.
    let mut reg_totals: OrdMap<RegionId, f64> = OrdMap::new();
    for (_, prov) in db.provinces.iter() {
        if let Ok(rid) = prov.region_id.parse::<RegionId>() {
            let prev = reg_totals.get(&rid).copied().unwrap_or(0.0);
            reg_totals.insert(rid, prev + prov.production_total.unwrap_or(0.0));
        }
    }
    for (&rid, &tot) in reg_totals.iter() {
        if let Some(reg) = db.regions.get_mut(rid) {
            reg.production = Some(json!(tot));
        }
    }

    report
}

struct BfsSettlementCtx<'a> {
    start: ProvinceId,
    region_id: u32,
    max_hops: usize,
    adj: &'a [Vec<ProvinceId>],
    reg_of: &'a [u32],
    is_settlement: &'a [bool],
    visited_gen: &'a mut [u32],
    bfs_gen: u32,
    queue: &'a mut VecDeque<(ProvinceId, usize)>,
    hits: &'a mut Vec<ProvinceId>,
}

fn bfs_nearest_settlements(ctx: BfsSettlementCtx<'_>) {
    let BfsSettlementCtx {
        start,
        region_id,
        max_hops,
        adj,
        reg_of,
        is_settlement,
        visited_gen,
        bfs_gen,
        queue,
        hits,
    } = ctx;
    queue.clear();
    hits.clear();
    let sidx = start.as_u32() as usize;
    visited_gen[sidx] = bfs_gen;
    queue.push_back((start, 0usize));
    let mut found_depth: Option<usize> = None;
    while let Some((cur, depth)) = queue.pop_front() {
        if let Some(fd) = found_depth
            && depth > fd
        {
            break;
        }
        if depth > max_hops {
            break;
        }
        let cidx = cur.as_u32() as usize;
        if cur != start && is_settlement[cidx] && reg_of[cidx] == region_id {
            found_depth = Some(depth);
            hits.push(cur);
            continue;
        }
        if depth == max_hops {
            continue;
        }
        for &nxt in &adj[cidx] {
            let nidx = nxt.as_u32() as usize;
            if nidx < visited_gen.len() && visited_gen[nidx] != bfs_gen && reg_of[nidx] == region_id
            {
                visited_gen[nidx] = bfs_gen;
                queue.push_back((nxt, depth + 1));
            }
        }
    }
    hits.sort_by(|a, b| a.cmp_numeric(*b));
}

fn hash_i64_64(h: u64, v: i64) -> u64 {
    let mut buf = [0_u8; 24];
    let mut pos = buf.len();
    let neg = v < 0;
    let mut uv = if neg { (-(v + 1)) as u64 + 1 } else { v as u64 };
    loop {
        pos -= 1;
        buf[pos] = b'0' + (uv % 10) as u8;
        uv /= 10;
        if uv == 0 {
            break;
        }
    }
    if neg {
        pos -= 1;
        buf[pos] = b'-';
    }
    sim_core::rng::fnv1a_64_continue(h, &buf[pos..])
}

static GOOD_CLASS_CACHE: OnceLock<OrdMap<String, String>> = OnceLock::new();

/// Seeds exact `good_id -> class_id` mappings from `gd.items_herbs` and `gd.map_resources`.
pub fn init_good_classes_from_gd(gd: &GameData) {
    let mut map = OrdMap::new();
    for (_, _, h) in gd.items_herbs.herbs.iter() {
        let band = h.rarity.clamp(1, 6).div_ceil(2).clamp(1, 3);
        map.insert(h.id.clone(), format!("herb{band}"));
    }
    if let Some(sim_data::DataVal::Map(rk_map)) = gd.map_resources.config.get("resource_kind") {
        for (mid, kind_dv) in rk_map.iter() {
            if let Some(kind) = kind_dv.as_str()
                && kind != "linh_thach"
            {
                let rarity = gd
                    .items_materials
                    .get_by_key(mid)
                    .map_or(1, |m| m.rarity.clamp(1, 6));
                let band = if rarity >= 3 { 2 } else { 1 };
                map.insert(mid.clone(), format!("{kind}{band}"));
            }
        }
    }
    if !map.is_empty() {
        let _ = GOOD_CLASS_CACHE.set(map);
    }
}

/// Maps a good ID (`"ngung_khi_thao"`, `"huyen_thiet"`, ...) to its exact class ID (`"herb1"`, `"ore1"`, ...).
#[must_use]
pub fn classify_good_class_id(good: &str) -> String {
    if let Some(cls) = GOOD_CLASS_CACHE.get().and_then(|m| m.get(&good.to_owned())) {
        return cls.clone();
    }
    if good.ends_with(|c: char| c.is_ascii_digit()) {
        return good.to_owned();
    }
    let kind = if good.contains("cot") || good.contains("yeu") {
        "beast"
    } else if good.contains("thiet")
        || good.contains("ngoc")
        || good.contains("dong")
        || good.contains("thach")
        || good.contains("kim")
    {
        "ore"
    } else if good.contains("linh_tuyen") || good.contains("hoa_tinh") || good.contains("loi_kich")
    {
        "special"
    } else {
        "herb"
    };
    format!("{kind}1")
}
