//! Province building cost, upkeep, slot caps, and action helpers (used by Lane 3C).
//!
//! Mirrors `src/gameplay/world/province_buildings.gd` and `assets/data/province_buildings.json`.

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Value, json};
use sim_core::{OrdMap, ProvinceId, SectId, SimError, SimResult, gmath};
use sim_data::{DataVal, GameData, ProvinceRecord};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use super::provinces_season::province_config;
use crate::economy::ord_map_to_json;

/// Parsed `assets/data/province_buildings.json` configuration.
#[derive(Debug, Clone, Deserialize)]
pub struct BuildingConfig {
    pub ruin_seasons: i64,
    pub start_enabled: bool,
    pub kinds: OrdMap<String, BuildingKindDef>,
    #[serde(default = "default_growth_skip_kinds")]
    pub growth_skip_kinds: Vec<String>,
    #[serde(default = "default_growth_step_levels")]
    pub growth_step_levels: OrdMap<String, i64>,
}

/// Definition of one province building kind.
#[derive(Debug, Clone, Deserialize)]
pub struct BuildingKindDef {
    pub name: String,
    #[serde(default)]
    pub name_vi: String,
    pub group: String,
    pub track: String,
    pub kind: String,
    #[serde(default)]
    pub work: String,
    #[serde(default)]
    pub element: bool,
    #[serde(default)]
    pub acts: String,
    #[serde(default)]
    pub sites: Vec<String>,
    #[serde(default)]
    pub needs: String,
    pub cost_lt: f64,
    pub growth: f64,
    #[serde(default = "default_one_i64")]
    pub seasons: i64,
    #[serde(default)]
    pub upkeep: f64,
    #[serde(default)]
    pub upkeep_site_frac: f64,
    #[serde(default)]
    pub staff: f64,
    #[serde(default)]
    pub live: bool,
    #[serde(default)]
    pub cap_b: f64,
    #[serde(default)]
    pub infra: f64,
    #[serde(default)]
    pub market_kind: String,
    #[serde(default)]
    pub value_per_member: f64,
}

const fn default_one_i64() -> i64 {
    1
}

fn default_growth_skip_kinds() -> Vec<String> {
    vec!["linh_thach".to_owned()]
}

fn default_growth_step_levels() -> OrdMap<String, i64> {
    let mut m = OrdMap::new();
    m.insert("beast".to_owned(), 2);
    m
}

static BUILDING_CFG_CACHE: OnceLock<BuildingConfig> = OnceLock::new();

fn default_building_config() -> BuildingConfig {
    BuildingConfig {
        ruin_seasons: 4,
        start_enabled: true,
        kinds: OrdMap::new(),
        growth_skip_kinds: default_growth_skip_kinds(),
        growth_step_levels: default_growth_step_levels(),
    }
}

/// Parses a [`BuildingConfig`] directly from loaded [`GameData`].
#[must_use]
pub fn building_config_from_gd(gd: &GameData) -> BuildingConfig {
    if gd.province_buildings.kinds.is_empty() && gd.province_buildings.config.is_empty() {
        return default_building_config();
    }
    let ruin_seasons = gd
        .province_buildings
        .config
        .get("ruin_seasons")
        .and_then(DataVal::as_i64)
        .unwrap_or(4);
    let start_enabled = gd
        .province_buildings
        .config
        .get("start_enabled")
        .and_then(DataVal::as_bool)
        .unwrap_or(true);
    let growth_skip_kinds: Vec<String> = gd
        .province_buildings
        .config
        .get("growth_skip_kinds")
        .and_then(DataVal::as_list)
        .map(|arr| {
            arr.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_else(default_growth_skip_kinds);
    let growth_step_levels: OrdMap<String, i64> = gd
        .province_buildings
        .config
        .get("growth_step_levels")
        .and_then(DataVal::as_map)
        .map(|m| {
            let mut out = OrdMap::new();
            for (k, v) in m.iter() {
                if let Some(n) = v.as_i64() {
                    out.insert(k.clone(), n.max(1));
                }
            }
            out
        })
        .unwrap_or_else(default_growth_step_levels);
    let kinds: OrdMap<String, BuildingKindDef> =
        serde_json::from_value(ord_map_to_json(&gd.province_buildings.kinds)).unwrap_or_default();
    BuildingConfig {
        ruin_seasons,
        start_enabled,
        kinds,
        growth_skip_kinds,
        growth_step_levels,
    }
}

/// Seeds the cached [`BuildingConfig`] from loaded [`GameData`].
pub fn init_building_config_from_gd(gd: &GameData) {
    if !gd.province_buildings.kinds.is_empty() || !gd.province_buildings.config.is_empty() {
        let _ = BUILDING_CFG_CACHE.set(building_config_from_gd(gd));
    }
}

/// Returns cached [`BuildingConfig`] seeded via [`init_building_config_from_gd`].
#[must_use]
pub fn building_config() -> &'static BuildingConfig {
    static FALLBACK: OnceLock<BuildingConfig> = OnceLock::new();
    BUILDING_CFG_CACHE
        .get()
        .unwrap_or_else(|| FALLBACK.get_or_init(default_building_config))
}

/// Cost to raise building `kind` to `next_level` (`cost_lt * growth^(next_level - 1)`).
#[must_use]
pub fn building_cost(kind: &str, next_level: i64) -> f64 {
    building_cost_with_free(kind, next_level, next_level)
}

/// Cost to raise building `kind` to `next_level` with `track_surcharge` above `free_level`.
#[must_use]
pub fn building_cost_with_free(kind: &str, next_level: i64, free_level: i64) -> f64 {
    let Some(def) = building_config().kinds.get(kind) else {
        return 0.0;
    };
    let lv = next_level.max(1) as f64;
    let over = (next_level.max(1) - free_level).max(0) as f64;
    let sur = gmath::pow(
        super::great_projects::great_project_config()
            .constants
            .track_surcharge,
        over,
    );
    gmath::floor(def.cost_lt * gmath::pow(def.growth, lv - 1.0) * sur + 0.5)
}

/// Build duration in seasons matching `province_buildings.gd:494`:
/// permanent kinds `max(1, seasons * next_level)`, upkept kinds `1 + floor(next_level / 3)`.
#[must_use]
pub fn building_build_seasons(kind: &str, next_level: i64) -> i64 {
    let lv = next_level.max(1);
    let Some(def) = building_config().kinds.get(kind) else {
        return 1;
    };
    if def.kind == "permanent" {
        (def.seasons.max(1) * lv).max(1)
    } else {
        (1 + lv / 3).max(1)
    }
}

/// Seasonal upkeep for `level` of `kind` (`upkeep * level`).
#[must_use]
pub fn building_upkeep(kind: &str, level: i64) -> f64 {
    building_upkeep_with_site(kind, level, 0.0)
}

/// Key storing total site base value inside [`province_site_values`].
const ALL_SITES_KEY: &str = "__all__";

/// Converts a legacy v1 `Array` of `{kind, level, ...}` building dicts into a canonical keyed
/// `Object` (`kind -> id -> "{kind}#{n}"`) matching `sim-state/src/import_tables_norm.rs:146-164`.
fn array_to_buildings_map(arr: &[Value]) -> serde_json::Map<String, Value> {
    let mut map = serde_json::Map::new();
    for (idx, item) in arr.iter().enumerate() {
        let Some(obj) = item.as_object() else {
            continue;
        };
        let base_key = obj
            .get("kind")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map_or_else(|| format!("_row_{idx}"), str::to_owned);
        let key = if !map.contains_key(&base_key) {
            base_key
        } else if let Some(bid) = obj
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty() && !map.contains_key(*s))
        {
            bid.to_owned()
        } else {
            (2_usize..)
                .map(|n| format!("{base_key}#{n}"))
                .find(|c| !map.contains_key(c))
                .unwrap_or_else(|| format!("_row_{idx}"))
        };
        map.insert(key, Value::Object(obj.clone()));
    }
    map
}

/// Normalizes `prov.buildings` in place from legacy v1 `Array` or `None` into a keyed `Object`
/// without wiping existing buildings (`RC03-P0-10`) and without `spin_loop`/`unreachable!()`.
pub fn try_normalize_buildings_map(
    val: &mut Option<Value>,
) -> Option<&mut serde_json::Map<String, Value>> {
    if !matches!(val, Some(Value::Object(_))) {
        let map = match val.take() {
            Some(Value::Array(arr)) => array_to_buildings_map(&arr),
            _ => serde_json::Map::new(),
        };
        *val = Some(Value::Object(map));
    }
    val.as_mut().and_then(Value::as_object_mut)
}

/// Normalizes `prov.buildings` in place from legacy v1 `Array` or `None` into a keyed `Object`
/// without wiping existing buildings (`RC03-P0-10`) and without `core::hint::spin_loop()` (`RC6-03-P3-02`).
pub fn normalize_buildings_map(val: &mut Option<Value>) -> &mut serde_json::Map<String, Value> {
    if !matches!(val, Some(Value::Object(_))) {
        let map = match val.take() {
            Some(Value::Array(arr)) => array_to_buildings_map(&arr),
            _ => serde_json::Map::new(),
        };
        *val = Some(Value::Object(map));
    }
    match val {
        Some(Value::Object(map)) => map,
        other => {
            *other = Some(Value::Object(serde_json::Map::new()));
            normalize_buildings_map(other)
        }
    }
}

/// Read-only snapshot of province buildings as `(map_key, kind, entry)` tuples, preserving
/// duplicate-kind map keys for both v2 `Object` and legacy v1 `Array` layouts.
#[must_use]
pub fn read_buildings_keyed_snapshot(val: Option<&Value>) -> Vec<(String, String, Value)> {
    let mut out = match val {
        Some(Value::Object(map)) => map
            .iter()
            .map(|(k, v)| {
                let kind = v
                    .get("kind")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(k.as_str())
                    .to_owned();
                (k.clone(), kind, v.clone())
            })
            .collect(),
        Some(Value::Array(arr)) => array_to_buildings_map(arr)
            .into_iter()
            .map(|(k, v)| {
                let kind = v
                    .get("kind")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(k.as_str())
                    .to_owned();
                (k, kind, v)
            })
            .collect(),
        _ => Vec::new(),
    };
    out.sort_by(|a, b| a.1.cmp(&b.1).then_with(|| a.0.cmp(&b.0)));
    out
}

/// Read-only snapshot of province buildings as `(kind, entry)` pairs, handling both v2 `Object`
/// and legacy v1 `Array` layouts (`RC03-P0-10`).
#[must_use]
pub fn read_buildings_snapshot(val: Option<&Value>) -> Vec<(String, Value)> {
    match val {
        Some(Value::Object(map)) => {
            let mut out: Vec<(String, Value)> = map
                .iter()
                .map(|(k, v)| {
                    let kind = v
                        .get("kind")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .unwrap_or(k.as_str())
                        .to_owned();
                    (kind, v.clone())
                })
                .collect();
            out.sort_by(|a, b| a.0.cmp(&b.0));
            out
        }
        Some(Value::Array(arr)) => {
            let mut out: Vec<(String, Value)> = arr
                .iter()
                .enumerate()
                .filter_map(|(idx, v)| {
                    let obj = v.as_object()?;
                    let kind = obj
                        .get("kind")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map_or_else(|| format!("b_{idx}"), str::to_owned);
                    Some((kind, v.clone()))
                })
                .collect();
            out.sort_by(|a, b| a.0.cmp(&b.0));
            out
        }
        _ => Vec::new(),
    }
}

/// Zero-clone visitor over province buildings yielding `(map_key, kind, entry)` for both v2
/// `Object` and legacy v1 `Array` layouts.
pub(crate) fn visit_buildings<'a>(
    val: Option<&'a Value>,
    mut f: impl FnMut(&'a str, &'a str, &'a Value),
) {
    match val {
        Some(Value::Object(map)) => {
            for (k, v) in map {
                let kind = v
                    .get("kind")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(k.as_str());
                f(k.as_str(), kind, v);
            }
        }
        Some(Value::Array(arr)) => {
            for v in arr {
                if !v.is_object() {
                    continue;
                }
                let kind = v
                    .get("kind")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or("");
                f("", kind, v);
            }
        }
        _ => {}
    }
}

/// Returns `true` when any non-ruined building in `val` has `unpaid > 0 && level > 0`.
pub(crate) fn has_unpaid_building(val: Option<&Value>) -> bool {
    let mut found = false;
    visit_buildings(val, |_, _, entry| {
        if found {
            return;
        }
        let ruined = entry
            .get("ruined")
            .and_then(Value::as_bool)
            .unwrap_or(false)
            || matches!(
                entry.get("state").and_then(Value::as_str),
                Some("ruined" | "cancelled")
            );
        if !ruined
            && entry.get("unpaid").and_then(Value::as_i64).unwrap_or(0) > 0
            && entry.get("level").and_then(Value::as_i64).unwrap_or(0) > 0
        {
            found = true;
        }
    });
    found
}

/// Sums site base values (`base_output * unit_value`) for `prov` by place kind, plus `"__all__"`
/// total (mirroring `province_buildings.gd:295-315`).
#[must_use]
pub fn province_site_values(db: &WorldDb, prov: &ProvinceRecord) -> OrdMap<String, f64> {
    let mp_cfg = super::map_production::map_production_config();
    let mut out = OrdMap::new();
    let mut total = 0.0;
    for pl_s in &prov.places {
        let Some(pl_id) = parse_prefixed_id::<sim_core::PlaceId>("l", pl_s) else {
            continue;
        };
        let Some(pl) = db.places.get(pl_id) else {
            continue;
        };
        let (Some(site), Some(_qi)) = (pl.site.as_ref().and_then(Value::as_object), pl.qi.as_ref())
        else {
            continue;
        };
        let base_out = site
            .get("base_output")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let res = site.get("resource").and_then(Value::as_str).unwrap_or("");
        let uv = mp_cfg.unit_value.get(res).copied().unwrap_or(1.0);
        let sv = (base_out * uv).max(0.0);
        if sv > 0.0 {
            total += sv;
            let pk = pl.kind.as_deref().unwrap_or("");
            if let Some(prev) = out.get_mut(pk) {
                *prev += sv;
            } else {
                out.insert(pk.to_owned(), sv);
            }
        }
    }
    out.insert(ALL_SITES_KEY.to_owned(), total);
    out
}

/// Seasonal upkeep for `level` of `kind`, filtering `site_vals` to `def.sites` (or all sites for
/// `acts == "all_sites"`) and multiplying `upkeep_site_frac * matching_site_val * level`
/// (mirroring `province_buildings.gd:360-370`, `RC03-P1-17`).
#[must_use]
pub fn building_upkeep_for_sites(kind: &str, level: i64, site_vals: &OrdMap<String, f64>) -> f64 {
    let Some(def) = building_config().kinds.get(kind) else {
        return 0.0;
    };
    if !def.live || def.kind != "upkept" || level <= 0 {
        return 0.0;
    }
    let lv = level as f64;
    let mut u = def.upkeep * lv;
    if def.upkeep_site_frac > 0.0 {
        let matching = if def.acts == "all_sites" {
            site_vals.get(ALL_SITES_KEY).copied().unwrap_or(0.0)
        } else if def.acts == "sites" {
            def.sites
                .iter()
                .map(|sk| site_vals.get(sk).copied().unwrap_or(0.0))
                .sum()
        } else {
            0.0
        };
        if matching > 0.0 {
            u = def.upkeep_site_frac * matching * lv;
        }
    }
    u
}

/// Seasonal upkeep for `level` of `kind`, honoring both flat `upkeep * level` and
/// `upkeep_site_frac * site_value * level` (`RC03-P1-17`).
#[must_use]
pub fn building_upkeep_with_site(kind: &str, level: i64, site_value: f64) -> f64 {
    let Some(def) = building_config().kinds.get(kind) else {
        return 0.0;
    };
    if !def.live || def.kind != "upkept" || level <= 0 {
        return 0.0;
    }
    let lv = level as f64;
    let flat = def.upkeep * lv;
    if def.upkeep_site_frac > 0.0 && site_value > 0.0 {
        def.upkeep_site_frac * site_value * lv
    } else {
        flat
    }
}

/// Slot capacity for `prov` matching `provinces.json` F5 (`base_slots[seat_kind] + floor(pop / slot_pop_step)`).
#[must_use]
pub fn building_slots_cap(prov: &ProvinceRecord) -> i64 {
    let pcfg = province_config();
    if prov.kind.as_deref() != Some("settlement") {
        return pcfg.wild_slots;
    }
    let sk = prov.seat_kind.as_deref().unwrap_or("village");
    let base = pcfg.base_slots.get(sk).copied().unwrap_or(2);
    let pop = prov.population.unwrap_or(0.0).max(0.0);
    let extra = if pcfg.slot_pop_step > 0.0 {
        gmath::floori(pop / pcfg.slot_pop_step)
    } else {
        0
    };
    base + extra
}

/// Count of distinct building slots occupied in `prov` (handles Object and legacy Array).
#[must_use]
pub fn building_slots_used(prov: &ProvinceRecord) -> i64 {
    match prov.buildings.as_ref() {
        Some(Value::Object(m)) => m.len() as i64,
        Some(Value::Array(a)) => a.len() as i64,
        _ => 0,
    }
}

/// Resolves the controlling sect holding `prov.seat_place` (or a `minor_seat`/`great_seat` in
/// `prov.places`), falling back to `region.holder` (`province_buildings.gd:606-617`, `RC-W5AR5-06`).
/// Prefers active sects first; falls back to an existing non-active holder only if no active sect matches.
#[must_use]
pub fn province_payer_sect(db: &WorldDb, prov: &sim_data::ProvinceRecord) -> Option<SectId> {
    let resolve = |require_active: bool| {
        let check = |raw: &str| {
            raw.parse::<SectId>().ok().filter(|&sid| {
                db.sects.get(sid).is_some_and(|s| {
                    !require_active || s.status.as_deref().unwrap_or("active") == "active"
                })
            })
        };
        let direct = prov
            .seat_place
            .as_deref()
            .and_then(|sp| parse_prefixed_id::<sim_core::PlaceId>("l", sp))
            .and_then(|pl_id| db.places.get(pl_id))
            .and_then(|pl| {
                pl.sect_id
                    .as_deref()
                    .filter(|s| !s.is_empty())
                    .or_else(|| pl.holder.as_ref().and_then(Value::as_str))
            })
            .and_then(check);
        direct
            .or_else(|| {
                prov.places.iter().find_map(|pl_s| {
                    let pl = db
                        .places
                        .get(parse_prefixed_id::<sim_core::PlaceId>("l", pl_s)?)?;
                    if !matches!(pl.kind.as_deref(), Some("minor_seat" | "great_seat")) {
                        return None;
                    }
                    let raw = pl
                        .sect_id
                        .as_deref()
                        .filter(|s| !s.is_empty())
                        .or_else(|| pl.holder.as_ref().and_then(Value::as_str))?;
                    check(raw)
                })
            })
            .or_else(|| {
                prov.region_id
                    .parse::<sim_core::RegionId>()
                    .ok()
                    .and_then(|rid| db.regions.get(rid))
                    .and_then(|r| r.holder.as_ref())
                    .and_then(Value::as_str)
                    .and_then(check)
            })
    };
    resolve(true).or_else(|| resolve(false))
}

/// Groups province IDs by the active sect holding `prov.seat_place` (or its seat place in
/// `prov.places`), falling back to the region holder (`province_buildings.gd:606-617`).
#[must_use]
pub fn provinces_by_payer(db: &WorldDb) -> OrdMap<SectId, Vec<ProvinceId>> {
    let mut out: OrdMap<SectId, Vec<ProvinceId>> = OrdMap::new();
    for (pid, prov) in db.provinces.iter() {
        let Some(sid) = province_payer_sect(db, prov).filter(|&s| {
            db.sects
                .get(s)
                .is_some_and(|rec| rec.status.as_deref() == Some("active"))
        }) else {
            continue;
        };
        if let Some(list) = out.get_mut(&sid) {
            list.push(pid);
        } else {
            out.insert(sid, vec![pid]);
        }
    }
    out
}

/// Constructs, repairs, or upgrades a province building, charging the payer sect strictly through `MoneyLedger`.
pub fn construct_or_upgrade(
    db: &mut WorldDb,
    province_id: &str,
    kind: &str,
    payer_sect: SectId,
) -> SimResult<i64> {
    let pid: ProvinceId =
        parse_prefixed_id("v", province_id).ok_or_else(|| SimError::InvalidId {
            expected_prefix: "v",
            raw: province_id.to_owned(),
        })?;
    let def = building_config()
        .kinds
        .get(kind)
        .ok_or_else(|| SimError::NotFound {
            kind: "building_kind",
            id: kind.to_owned(),
        })?;
    if !def.live {
        return Err(SimError::Invariant {
            reason: format!("building kind {kind} is not live"),
        });
    }
    let holder_ok = provinces_by_payer(db)
        .get(&payer_sect)
        .is_some_and(|list| list.contains(&pid));
    if !holder_ok {
        return Err(SimError::Invariant {
            reason: format!("sect {payer_sect} does not hold province {province_id}"),
        });
    }
    let (target_key, cur_lv, is_ruined, prev_id, prev_elem, slots_used, slots_cap, has_water) = {
        let prov = db.provinces.get(pid).ok_or_else(|| SimError::NotFound {
            kind: "province",
            id: province_id.to_owned(),
        })?;
        let snap = read_buildings_keyed_snapshot(prov.buildings.as_ref());
        let matching: Vec<&(String, String, Value)> = snap
            .iter()
            .filter(|(_, bk, v)| {
                bk == kind && v.get("state").and_then(Value::as_str) != Some("cancelled")
            })
            .collect();
        let non_building = matching
            .iter()
            .filter(|(_, _, v)| v.get("state").and_then(Value::as_str) != Some("building"))
            .min_by(|a, b| {
                let la = a.2.get("level").and_then(Value::as_i64).unwrap_or(0);
                let lb = b.2.get("level").and_then(Value::as_i64).unwrap_or(0);
                la.cmp(&lb).then_with(|| a.0.cmp(&b.0))
            });
        if !matching.is_empty() && non_building.is_none() {
            return Err(SimError::Invariant {
                reason: format!("building {kind} in {province_id} is already building"),
            });
        }
        let (tkey, cur, ruined, pid_val, pelem) = match non_building {
            Some((mk, _, e)) => (
                Some(mk.clone()),
                e.get("level").and_then(Value::as_i64).unwrap_or(0),
                e.get("ruined").and_then(Value::as_bool).unwrap_or(false)
                    || e.get("state").and_then(Value::as_str) == Some("ruined"),
                e.get("id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                e.get("element").and_then(Value::as_str).map(str::to_owned),
            ),
            None => (None, 0, false, None, None),
        };
        let coast_ok = match prov.coast.as_ref() {
            Some(Value::Bool(b)) => *b,
            Some(Value::Number(n)) => n.as_f64().unwrap_or(0.0) > 0.0,
            Some(Value::String(s)) => !s.is_empty() && s != "0" && s != "false",
            _ => false,
        };
        (
            tkey,
            cur,
            ruined,
            pid_val,
            pelem,
            building_slots_used(prov),
            building_slots_cap(prov),
            prov.river_tiles.unwrap_or(0) > 0 || coast_ok,
        )
    };
    if def.needs == "water" && !has_water {
        return Err(SimError::Invariant {
            reason: format!("building kind {kind} requires water in {province_id}"),
        });
    }
    if target_key.is_none() && slots_used >= slots_cap {
        return Err(SimError::Invariant {
            reason: format!("no free building slots in {province_id}"),
        });
    }
    let is_repair = is_ruined && cur_lv > 0;
    let next_lv = if is_repair { cur_lv } else { cur_lv + 1 };
    let sect_eco = crate::sects::economy::sect_economy_config_current();
    let free = i64::from(crate::sects::works::free_level(
        &sect_eco, db, payer_sect, &def.track,
    ));
    let cost = if is_repair {
        gmath::floor(building_cost_with_free(kind, next_lv, free) * 0.5 + 0.5).max(1.0)
    } else {
        building_cost_with_free(kind, next_lv, free)
    };
    let raw_seasons = building_build_seasons(kind, next_lv);
    let build_left = if is_repair {
        gmath::round((raw_seasons as f64) * 0.5).max(1.0) as i64
    } else {
        raw_seasons
    };
    let goods_frac = crate::economy::economy_config()
        .demand
        .goods_frac
        .clamp(0.0, 1.0);
    let cash_cost = gmath::floor(cost * (1.0 - goods_frac) + 0.5);
    let goods_cost = (cost - cash_cost).max(0.0);
    if cash_cost > 0.0 {
        db.ledger
            .burn(&Holder::Sect(payer_sect), cash_cost, &MoneyCause::Works)?;
    }
    if goods_cost > 0.0
        && let Some(sect) = db.sects.get_mut(payer_sect)
    {
        sect.kind_due = Some(sect.kind_due.unwrap_or(0.0) + goods_cost);
    }
    if let Some(prov) = db.provinces.get_mut(pid) {
        let entry_id = prev_id.unwrap_or_else(|| {
            let n = prov
                .extras
                .get("next_building")
                .and_then(Value::as_i64)
                .unwrap_or(1)
                .max(1);
            prov.extras.insert("next_building".to_owned(), json!(n + 1));
            format!("{province_id}_b{n}")
        });
        let map_key = target_key.unwrap_or_else(|| kind.to_owned());
        let stored_lv = if is_repair { 0 } else { cur_lv };
        if let Some(map) = try_normalize_buildings_map(&mut prov.buildings) {
            let mut obj = map
                .get(&map_key)
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            obj.insert("id".to_owned(), Value::String(entry_id));
            obj.insert("kind".to_owned(), Value::String(kind.to_owned()));
            obj.insert("level".to_owned(), json!(stored_lv));
            obj.insert("target".to_owned(), json!(next_lv));
            obj.insert("state".to_owned(), Value::String("building".to_owned()));
            obj.insert("left".to_owned(), json!(build_left));
            obj.insert("ruined".to_owned(), Value::Bool(false));
            obj.insert("unpaid".to_owned(), json!(0));
            obj.insert("infra".to_owned(), json!(def.infra));
            obj.insert("cap_b".to_owned(), json!(def.cap_b));
            if let Some(el) = prev_elem {
                obj.insert("element".to_owned(), Value::String(el));
            }
            map.insert(map_key, Value::Object(obj));
        }
    }
    Ok(next_lv)
}
