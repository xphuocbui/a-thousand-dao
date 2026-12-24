//! Province building cost, upkeep, slot caps, and action helpers (used by Lane 3C).
//!
//! Mirrors `src/gameplay/world/province_buildings.gd` and `assets/data/province_buildings.json`.

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Value, json};
use sim_core::{OrdMap, ProvinceId, SectId, SimError, SimResult, gmath};
use sim_data::ProvinceRecord;
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use super::provinces_season::province_config;

/// Parsed `assets/data/province_buildings.json` configuration.
#[derive(Debug, Clone, Deserialize)]
pub struct BuildingConfig {
    pub ruin_seasons: i64,
    pub start_enabled: bool,
    pub kinds: OrdMap<String, BuildingKindDef>,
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
    pub cost_lt: f64,
    pub growth: f64,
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
}

/// Returns cached `province_buildings.json` config parsed via `include_str!`.
#[must_use]
pub fn building_config() -> &'static BuildingConfig {
    static CFG: OnceLock<BuildingConfig> = OnceLock::new();
    CFG.get_or_init(|| {
        let raw = include_str!("../../../../../assets/data/province_buildings.json");
        serde_json::from_str(raw).unwrap_or_else(|_| BuildingConfig {
            ruin_seasons: 4,
            start_enabled: true,
            kinds: OrdMap::new(),
        })
    })
}

/// Cost to raise building `kind` to `next_level` (`cost_lt * growth^(next_level - 1)`).
#[must_use]
pub fn building_cost(kind: &str, next_level: i64) -> f64 {
    let Some(def) = building_config().kinds.get(&kind.to_owned()) else {
        return 0.0;
    };
    let lv = next_level.max(1) as f64;
    gmath::floor(def.cost_lt * gmath::pow(def.growth, lv - 1.0) + 0.5)
}

/// Seasonal upkeep for `level` of `kind` (`upkeep * level`).
#[must_use]
pub fn building_upkeep(kind: &str, level: i64) -> f64 {
    let Some(def) = building_config().kinds.get(&kind.to_owned()) else {
        return 0.0;
    };
    if def.kind != "upkept" || level <= 0 {
        return 0.0;
    }
    def.upkeep * (level as f64)
}

/// Slot capacity for `prov` matching `provinces.json` F5 (`base_slots[seat_kind] + floor(pop / slot_pop_step)`).
#[must_use]
pub fn building_slots_cap(prov: &ProvinceRecord) -> i64 {
    let pcfg = province_config();
    if prov.kind.as_deref() != Some("settlement") {
        return pcfg.wild_slots;
    }
    let sk = prov.seat_kind.as_deref().unwrap_or("village");
    let base = pcfg.base_slots.get(&sk.to_owned()).copied().unwrap_or(2);
    let pop = prov.population.unwrap_or(0.0).max(0.0);
    let extra = if pcfg.slot_pop_step > 0.0 {
        gmath::floori(pop / pcfg.slot_pop_step)
    } else {
        0
    };
    base + extra
}

/// Count of distinct building slots occupied in `prov`.
#[must_use]
pub fn building_slots_used(prov: &ProvinceRecord) -> i64 {
    prov.buildings
        .as_ref()
        .and_then(Value::as_object)
        .map_or(0, |m| m.len() as i64)
}

/// Groups province IDs by the active sect holding their region/seat.
#[must_use]
pub fn provinces_by_payer(db: &WorldDb) -> OrdMap<SectId, Vec<ProvinceId>> {
    let mut out: OrdMap<SectId, Vec<ProvinceId>> = OrdMap::new();
    for (pid, prov) in db.provinces.iter() {
        let holder_sid = prov
            .region_id
            .parse::<sim_core::RegionId>()
            .ok()
            .and_then(|rid| db.regions.get(rid))
            .and_then(|r| r.holder.as_ref())
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<SectId>().ok());
        let Some(sid) = holder_sid else {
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

/// Constructs or upgrades a province building, charging the payer sect strictly through `MoneyLedger`.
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
        .get(&kind.to_owned())
        .ok_or_else(|| SimError::NotFound {
            kind: "building_kind",
            id: kind.to_owned(),
        })?;
    let (cur_lv, slots_used, slots_cap) = {
        let prov = db.provinces.get(pid).ok_or_else(|| SimError::NotFound {
            kind: "province",
            id: province_id.to_owned(),
        })?;
        let cur = prov
            .buildings
            .as_ref()
            .and_then(|b| b.get(kind))
            .and_then(|e| e.get("level"))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        (cur, building_slots_used(prov), building_slots_cap(prov))
    };
    if cur_lv == 0 && slots_used >= slots_cap {
        return Err(SimError::Invariant {
            reason: format!("no free building slots in {province_id}"),
        });
    }
    let next_lv = cur_lv + 1;
    let cost = building_cost(kind, next_lv);
    db.ledger
        .burn(&Holder::Sect(payer_sect), cost, &MoneyCause::Works)?;
    if let Some(prov) = db.provinces.get_mut(pid) {
        let mut map = prov
            .buildings
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        map.insert(
            kind.to_owned(),
            json!({
                "kind": kind,
                "level": next_lv,
                "ruined": false,
                "unpaid": 0,
                "infra": def.infra,
                "cap_b": def.cap_b,
            }),
        );
        prov.buildings = Some(Value::Object(map));
    }
    Ok(next_lv)
}
