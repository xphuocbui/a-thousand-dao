//! Province dynamics, map production, cave abode, buildings, great projects, and map changes (Lane 3A-1).
//!
//! Owns pipeline hooks `S2_spring`, `S6_map_prod`, `S6_provinces`, `S6_abode`, and `S6_map_change`.

pub mod abode_land;
pub mod buildings;
pub mod buildings_halls;
pub mod cave_abode;
mod cave_abode_npc;
pub mod great_projects;
mod great_projects_elig;
mod great_projects_plan;
pub mod great_projects_sim;
mod great_projects_tick;
pub mod map_change;
pub mod map_production;
mod map_production_local;
mod provinces_events;
pub mod provinces_season;
mod provinces_season_steps;
mod provinces_topo;

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, OrdMap, PlaceId, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord, PlaceRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::bilingual::{BilingualEvent, log_bilingual};
use crate::tick_ctx::{NewsEntry, TickCtx};

pub use abode_land::{
    damped_share_density, effective_element_shares, herb_effective_density, is_layer1_work_dormant,
    share_work_pushes, share_works_density_bonus,
};
pub use buildings::{BuildingConfig, building_cost, building_upkeep, provinces_by_payer};
pub use buildings_halls::{sect_hall, tally_halls};
pub use cave_abode::{
    CaveAbodeConfig, claim_abode, claim_fee, free_level, grade_after, grade_cost, grade_tier_index,
    grade_upkeep, home_array_density, leave_abode, npc_raises, npc_roll, npc_season as s6_abode,
    price_mult, raise_abode, set_home_array_density, slots as abode_slots, top_grade,
};
pub use great_projects::{
    GreatProjectConfig, a_cap, check_gp_access, compute_gp_use_fee, contribute_project,
    effective_max_grade, effective_stage, h_red, is_gp_complete_active, on_holder_changed,
    plan_sect_allocation, scar_mult, start_refinement_order, study_mastery_mult,
};
pub use map_change::{
    CAUSE_CONQUEST, CAUSE_GOD_SHATTER, RealmCycleState, abs_season, is_conquest_cause, realm_state,
    s6_map_change, scar, transfer,
};
pub use map_production::{
    MapProductionConfig, MapProductionReport, next_reserve, reserve_factor, s6_map_prod,
};
pub(crate) use provinces_events::effective_building_level;
pub use provinces_season::{ProvEconCache, ProvinceConfig, ProvinceSeasonReport, s6_provinces};

/// Item rarity configuration derived from [`GameData::items_rarity`].
#[derive(Debug, Clone, Deserialize)]
pub struct ItemRarityConfig {
    pub rarity_max: i64,
    pub kind_offset: OrdMap<String, i64>,
    pub pill_band_edges: Vec<f64>,
    pub lost_decay_years: i64,
    pub lost_decay_rarity_max: i64,
}

static ITEM_RARITY_CACHE: OnceLock<ItemRarityConfig> = OnceLock::new();

fn default_item_rarity_config() -> ItemRarityConfig {
    let mut kind_offset = OrdMap::new();
    for (k, v) in [
        ("herb", 0),
        ("material", 1),
        ("artifact", 1),
        ("cong_phap", 2),
        ("artifact_blueprint", 2),
        ("pill", 1),
        ("talisman", 1),
        ("talisman_pattern", 0),
        ("beast_egg", 0),
        ("insect_brood", 1),
        ("treasure", 0),
    ] {
        kind_offset.insert(k.to_owned(), v);
    }
    ItemRarityConfig {
        rarity_max: 6,
        kind_offset,
        pill_band_edges: vec![20.0, 150.0, 1500.0, 8000.0, 60_000.0],
        lost_decay_years: 30,
        lost_decay_rarity_max: 4,
    }
}

/// Parses [`ItemRarityConfig`] directly from loaded [`GameData`].
#[must_use]
pub fn item_rarity_config_from_gd(gd: &GameData) -> ItemRarityConfig {
    if gd.items_rarity.rarity_max == 0 && gd.items_rarity.kind_offset.is_empty() {
        return default_item_rarity_config();
    }
    let mut kind_offset = OrdMap::new();
    for (k, &v) in gd.items_rarity.kind_offset.iter() {
        kind_offset.insert(k.clone(), i64::from(v));
    }
    ItemRarityConfig {
        rarity_max: i64::from(gd.items_rarity.rarity_max.max(1)),
        kind_offset,
        pill_band_edges: gd
            .items_rarity
            .pill_band_edges
            .iter()
            .map(|&v| f64::from(v))
            .collect(),
        lost_decay_years: i64::from(gd.items_rarity.lost_decay_years.max(1)),
        lost_decay_rarity_max: i64::from(gd.items_rarity.lost_decay_rarity_max.max(1)),
    }
}

/// Seeds cached [`ItemRarityConfig`] from loaded [`GameData`].
pub fn init_item_rarity_from_gd(gd: &GameData) {
    if gd.items_rarity.rarity_max > 0 || !gd.items_rarity.kind_offset.is_empty() {
        let _ = ITEM_RARITY_CACHE.set(item_rarity_config_from_gd(gd));
    }
}

/// Seeds all province/abode/building/project/resource/rarity config caches from [`GameData`].
pub fn init_province_configs_from_gd(gd: &GameData) {
    init_item_rarity_from_gd(gd);
    buildings::init_building_config_from_gd(gd);
    cave_abode::init_cave_abode_from_gd(gd);
    great_projects::init_great_project_config_from_gd(gd);
    map_production::init_map_production_from_gd(gd);
    provinces_season::init_province_config_from_gd(gd);
    provinces_season_steps::init_prod_work_gains_from_gd(gd);
}

/// Returns cached [`ItemRarityConfig`] seeded via [`init_item_rarity_from_gd`].
#[must_use]
pub fn item_rarity_config() -> &'static ItemRarityConfig {
    static FALLBACK: OnceLock<ItemRarityConfig> = OnceLock::new();
    ITEM_RARITY_CACHE
        .get()
        .unwrap_or_else(|| FALLBACK.get_or_init(default_item_rarity_config))
}

/// Returns the rarity tier (`1..=rarity_max`) of `item` matching `ItemRarity.of` (`RC03-P1-14`).
#[must_use]
pub fn item_rarity_of(item: &ItemRecord) -> i64 {
    let cfg = item_rarity_config();
    let kind = item.kind.as_deref().unwrap_or("");
    let tpl = crate::economy::goods::item_template(item);
    let cat = crate::economy::goods::goods_catalogue();
    let offset = cfg.kind_offset.get(&kind.to_owned()).copied().unwrap_or(0);
    let max_r = (cfg.rarity_max - 1).max(2);
    if kind == "talisman_pattern" {
        let mut pat_r = item.rarity.unwrap_or(2);
        if item.is_phu_bao_pattern == Some(true) {
            let pb_min = 2_i64.min(max_r);
            let th = item
                .tier_hint
                .as_ref()
                .and_then(Value::as_i64)
                .unwrap_or(pb_min);
            pat_r = th.clamp(pb_min, max_r) + 2;
        }
        return (pat_r + offset).clamp(2, cfg.rarity_max);
    }
    let rank = match kind {
        "herb" => cat
            .and_then(|c| c.good(tpl))
            .map(|g| g.rarity)
            .or(item.rarity)
            .unwrap_or(1),
        "material" => cat
            .and_then(|c| c.good(tpl))
            .map(|g| g.rarity)
            .or(item.rarity)
            .unwrap_or(1),
        "artifact" => item.grade.unwrap_or(0),
        "cong_phap" | "insect_brood" => item.tier.unwrap_or(0),
        "artifact_blueprint" => item.grade.unwrap_or(1),
        "diagram_manual" => item.grade.unwrap_or(0) + 1,
        "storage" | "beast_egg" => item.rarity.unwrap_or(1),
        "treasure" => item.rarity.unwrap_or(4),
        "pill" => {
            let price = cat
                .and_then(|c| c.pill_price(tpl))
                .or_else(|| cat.and_then(|c| c.good(tpl)).map(|g| g.unit_value))
                .or(item.value)
                .unwrap_or(1.0);
            let mut r = 1_i64;
            for &edge in &cfg.pill_band_edges {
                if price > edge {
                    r += 1;
                }
            }
            r
        }
        "talisman" => {
            if item.is_phu_bao == Some(true) {
                let pb_min = 2_i64.min(max_r);
                item.tier.unwrap_or(pb_min).clamp(pb_min, max_r) + 1
            } else if let Some(t) = item.tier {
                t.clamp(0, max_r)
            } else {
                let mat_r = item
                    .extras
                    .get("material_rarity")
                    .and_then(Value::as_i64)
                    .unwrap_or(1);
                (mat_r - 1).clamp(0, max_r)
            }
        }
        _ => item.rarity.unwrap_or(1),
    };
    (rank + offset).clamp(1, cfg.rarity_max)
}

/// Summary report emitted by `s2_spring`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SpringReport {
    /// Number of ordinary lost items decayed and removed.
    pub decayed_items: usize,
    /// Updated `w_talent.mean_raw`.
    pub mean_raw: f64,
    /// Updated `w_talent.mean_s`.
    pub mean_s: f64,
    /// Living non-beast cultivator count folded into `w_talent`.
    pub talent_n: usize,
}

/// Executes pipeline hook `S2_spring`: Spring lost-item decay and `TalentPlace` recompute.
///
/// Matches `world_ticker.gd:499-530` (runs only when `ctx.season == 0`, consumes zero `rng` draws).
pub fn s2_spring(
    gd: &GameData,
    db: &mut WorldDb,
    _rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
) -> SpringReport {
    let mut report = SpringReport::default();
    if ctx.season != 0 {
        return report;
    }

    let decayed = decay_lost_items(db, ctx.year);
    report.decayed_items = decayed.len();
    for (name, owner, item_id) in decayed {
        let en = format!("Ordinary lost item {name} decayed at {owner}.");
        let vi = format!("Vật phẩm thất lạc {name} tại {owner} đã hư hao.");
        let mut data = Map::new();
        data.insert("item".to_owned(), json!(name));
        data.insert("place".to_owned(), json!(owner));
        data.insert("items".to_owned(), json!([item_id.clone()]));
        data.insert("text_key".to_owned(), json!("history.tick_item_decay"));
        let _ = log_bilingual(
            db,
            BilingualEvent {
                year: i64::from(ctx.year),
                season: i64::from(ctx.season),
                event_type: "tick_item_decay".to_owned(),
                en: en.clone(),
                vi,
                places: if owner.starts_with('l') {
                    vec![owner.clone()]
                } else {
                    Vec::new()
                },
                data,
                news: true,
                ..BilingualEvent::default()
            },
        );
        ctx.news.push(NewsEntry {
            category: "tick_item_decay".to_owned(),
            text_markup: en,
            entity_ids: vec![item_id, owner],
        });
    }

    let (mean_raw, mean_s, n) = recompute_talent_place(gd, db);
    report.mean_raw = mean_raw;
    report.mean_s = mean_s;
    report.talent_n = n;
    report
}

/// Removes ordinary lost items untouched for `lost_decay_years`, protecting named, bound,
/// reserved, consigned, any colon-prefixed custody owner (`claim:`, `auction:`, `vault:`,
/// `showcase:`, `market:`, `stash:`), and high-rarity (`>= lost_decay_rarity_max`) items.
/// Stamps `lost_since = cur_y` on lost items missing it so tracking starts deterministically.
pub fn decay_lost_items(db: &mut WorldDb, year: i32) -> Vec<(String, String, String)> {
    let cfg = item_rarity_config();
    let keep_years = cfg.lost_decay_years.max(1);
    let rarity_cap = cfg.lost_decay_rarity_max;
    let cur_y = i64::from(year);
    let mut stamp_ids = Vec::new();
    let mut to_remove = Vec::new();
    for (id, item) in db.items.iter() {
        if item.lost != Some(true) {
            continue;
        }
        let owner = item.owner_id.as_deref().unwrap_or("");
        if owner.contains(':') {
            continue;
        }
        let Some(lost_since) = item.lost_since else {
            stamp_ids.push(id);
            continue;
        };
        if item.named.as_deref().is_some_and(|s| !s.is_empty())
            || item.unique == Some(true)
            || item.bound == Some(true)
            || item.reserved == Some(true)
            || item.consigned == Some(true)
            || item.shelf_protected == Some(true)
        {
            continue;
        }
        if cur_y - lost_since < keep_years {
            continue;
        }
        if item_rarity_of(item) >= rarity_cap {
            continue;
        }
        let name = item.name.clone().unwrap_or_else(|| item.id.clone());
        to_remove.push((id, name, owner.to_owned(), item.id.clone()));
    }
    for id in stamp_ids {
        if let Some(it) = db.items.get_mut(id) {
            it.lost_since = Some(cur_y);
        }
    }
    let mut removed = Vec::with_capacity(to_remove.len());
    for (id, name, owner, item_id) in to_remove {
        let _ = db.remove_item(id);
        removed.push((name, owner, item_id));
    }
    removed
}

/// Stacked shared density `q_i` at a place (base land density plus shared layer-2 array bonus;
/// personal layer-1 `home_array_density` is excluded per `IC-M2-10` / `talent_place.gd:8,88-96`).
#[must_use]
pub fn place_density_q(place: &PlaceRecord) -> f64 {
    let base = place.density.unwrap_or(1.0);
    let array_bonus = place
        .array
        .as_ref()
        .and_then(|v| v.get("density_bonus").and_then(Value::as_f64))
        .unwrap_or(0.0);
    let qi_bonus = place
        .qi
        .as_ref()
        .and_then(|v| v.get("density_bonus").and_then(Value::as_f64))
        .unwrap_or(0.0);
    (base + array_bonus + qi_bonus).max(0.1)
}

/// Canonical realm-stage curve group fallback matching `assets/data/cultivation_realms.json`.
const FALLBACK_STAGE_CURVE_GROUPS: [[&str; 4]; 5] = [
    ["lk_early", "lk_mid", "lk_late", "lk_late"],
    ["tc_so", "tc_trung", "tc_hau", "tc_dvm"],
    ["kd_so", "kd_trung", "kd_hau", "kd_dvm"],
    ["na", "na", "na", "na"],
    ["ht", "ht", "ht", "ht"],
];

fn resolve_stage_curve_group(gd: &GameData, realm_idx: usize, stage_idx: usize) -> &str {
    let s_idx = stage_idx.min(3);
    if let Some(group) = gd
        .realms
        .iter()
        .nth(realm_idx)
        .and_then(|(_, _, r)| r.stage_curve_groups.get(s_idx))
        .map(String::as_str)
        .filter(|s| !s.is_empty())
    {
        return group;
    }
    FALLBACK_STAGE_CURVE_GROUPS[realm_idx.min(FALLBACK_STAGE_CURVE_GROUPS.len() - 1)][s_idx]
}

fn resolve_element_count_factor(
    gd: &GameData,
    realm_idx: usize,
    stage_idx: usize,
    elem_count: usize,
) -> f64 {
    let group = resolve_stage_curve_group(gd, realm_idx, stage_idx);
    gd.character_attributes
        .sections
        .get("element_count_curve")
        .and_then(|m| m.get(&elem_count.to_string()))
        .and_then(|m| m.get(group))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0)
}

/// Computes `root_factor` for `person` from `linh_can` elements + innate variants and realm curve.
#[must_use]
pub fn person_root_factor(gd: &GameData, person: &PersonRecord) -> f64 {
    let n_cap = gd
        .character_attributes
        .sections
        .get("linh_can")
        .and_then(|s| s.get("n_cap"))
        .and_then(DataVal::as_i64)
        .unwrap_or(5)
        .max(1) as usize;
    let mut n = 0usize;
    if let Some(lc) = person.linh_can.as_ref() {
        if let Some(elems) = lc.get("elements").and_then(Value::as_object) {
            n += elems.len();
        }
        if let Some(vars) = lc.get("variants").and_then(Value::as_object) {
            for vk in vars.keys() {
                let is_innate = gd
                    .character_elements
                    .variants
                    .iter()
                    .find(|v| v.get("id").and_then(DataVal::as_str) == Some(vk.as_str()))
                    .and_then(|v| v.get("origin"))
                    .and_then(DataVal::as_str)
                    .is_some_and(|o| o == "innate");
                if is_innate {
                    n += 1;
                }
            }
        }
    }
    if n == 0 {
        n = 3;
    }
    n = n.min(n_cap);
    let realm_idx = person.realm_index.max(0) as usize;
    let stage_idx = (person.stage.max(0) as usize).min(3);
    resolve_element_count_factor(gd, realm_idx, stage_idx, n)
}

/// Recomputes `db.world.w_talent` (`mean_raw`, `mean_s`, `n`) over living non-beast NPCs.
pub fn recompute_talent_place(gd: &GameData, db: &mut WorldDb) -> (f64, f64, usize) {
    let gamma = 0.5;
    let m_lo = 0.5;
    let m_hi = 2.0;

    let n_cap = gd
        .character_attributes
        .sections
        .get("linh_can")
        .and_then(|s| s.get("n_cap"))
        .and_then(DataVal::as_i64)
        .unwrap_or(5)
        .max(1) as usize;
    let innate_variants: Vec<&str> = gd
        .character_elements
        .variants
        .iter()
        .filter(|v| v.get("origin").and_then(DataVal::as_str) == Some("innate"))
        .filter_map(|v| v.get("id").and_then(DataVal::as_str))
        .collect();
    let realm_cnt = gd.realms.len().max(FALLBACK_STAGE_CURVE_GROUPS.len());
    let mut curve_tbl: Vec<[[f64; 4]; 6]> = vec![[[1.0_f64; 4]; 6]; realm_cnt];
    for (ri, r_tbl) in curve_tbl.iter_mut().enumerate() {
        for (n, row) in r_tbl.iter_mut().enumerate().skip(1) {
            for (si, slot) in row.iter_mut().enumerate() {
                *slot = resolve_element_count_factor(gd, ri, si, n);
            }
        }
    }

    let mut place_q_cache = vec![f64::NAN; db.places.next_id() as usize + 1];
    let mut sect_seat = vec![0_u32; db.sects.next_id() as usize + 1];
    for (sid, sect) in db.sects.iter() {
        if let Some(hq) = sect
            .hq_place_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        {
            let idx = sid.get() as usize;
            if idx < sect_seat.len() {
                sect_seat[idx] = hq.get();
            }
        }
    }

    let mut raws = Vec::with_capacity(db.living().len());
    let mut sum_raw = 0.0;
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast || p.is_player {
            continue;
        }
        let target_place_raw = p
            .parsed_sect_id()
            .and_then(|sid| sect_seat.get(sid.get() as usize).copied())
            .filter(|&v| v > 0)
            .or_else(|| {
                p.location_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                    .map(|pl| pl.get())
            });
        let q = match target_place_raw {
            Some(pl_raw) => {
                let idx = pl_raw as usize;
                if idx < place_q_cache.len() && !place_q_cache[idx].is_nan() {
                    place_q_cache[idx]
                } else {
                    let val = PlaceId::from_u32(pl_raw)
                        .and_then(|pl_id| db.places.get(pl_id))
                        .map_or(1.0, place_density_q);
                    if idx < place_q_cache.len() {
                        place_q_cache[idx] = val;
                    }
                    val
                }
            }
            None => 1.0,
        };
        let mut n = 0usize;
        if let Some(lc) = p.linh_can.as_ref() {
            if let Some(elems) = lc.get("elements").and_then(Value::as_object) {
                n += elems.len();
            }
            if let Some(vars) = lc.get("variants").and_then(Value::as_object)
                && !vars.is_empty()
            {
                for vk in vars.keys() {
                    if innate_variants.contains(&vk.as_str()) {
                        n += 1;
                    }
                }
            }
        }
        if n == 0 {
            n = 3;
        }
        n = n.min(n_cap).min(5);
        let realm_idx = (p.realm_index.max(0) as usize).min(realm_cnt - 1);
        let stage_idx = (p.stage.max(0) as usize).min(3);
        let rf = curve_tbl[realm_idx][n][stage_idx];
        let raw_i = rf * q.max(0.1);
        sum_raw += raw_i;
        raws.push(raw_i);
    }

    let n = raws.len();
    let (mean_raw, mean_s) = if n == 0 {
        (1.0, 1.0)
    } else {
        let mr = sum_raw / (n as f64);
        let mut sum_s = 0.0;
        for raw_i in raws {
            let s_i = if mr > 0.0 {
                gmath::clamp_f64(gmath::pow(raw_i.max(1e-9) / mr, gamma), m_lo, m_hi)
            } else {
                1.0
            };
            sum_s += s_i;
        }
        (mr, sum_s / (n as f64))
    };

    let mut rec = OrdMap::new();
    rec.insert("id".to_owned(), Value::String("w_talent".to_owned()));
    rec.insert("mean_raw".to_owned(), json!(mean_raw));
    rec.insert("mean_s".to_owned(), json!(mean_s));
    rec.insert("n".to_owned(), json!(n as i64));
    db.world.w_talent = Some(rec);
    (mean_raw, mean_s, n)
}

/// Evaluates `TalentPlace` cultivation multiplier `s_i / mean_s` using stored `w_talent`.
#[must_use]
pub fn talent_mult(gd: &GameData, db: &WorldDb, person: &PersonRecord) -> f64 {
    let Some(wt) = db.world.w_talent.as_ref() else {
        return 1.0;
    };
    let mean_raw = wt.get("mean_raw").and_then(Value::as_f64).unwrap_or(1.0);
    let mean_s = wt.get("mean_s").and_then(Value::as_f64).unwrap_or(1.0);
    if mean_raw <= 0.0 || mean_s <= 0.0 {
        return 1.0;
    }
    let place_id = person
        .parsed_sect_id()
        .and_then(|sid| db.sects.get(sid))
        .and_then(|s| s.hq_place_id.as_deref())
        .or(person.location_id.as_deref())
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s));
    let q = place_id
        .and_then(|pl| db.places.get(pl))
        .map_or(1.0, place_density_q);
    let raw_i = person_root_factor(gd, person) * q.max(0.1);
    let s_i = gmath::clamp_f64(gmath::pow(raw_i.max(1e-9) / mean_raw, 0.5), 0.5, 2.0);
    s_i / mean_s
}

/// Returns `true` when `prov` has coastal access from typed `prov.coast` (bool, positive number,
/// or truthy string) or legacy `extras["coastal"]` / `extras["coast_tiles"]` (`T-044`).
#[must_use]
pub fn province_is_coastal(prov: &sim_data::ProvinceRecord) -> bool {
    let from_typed = match prov.coast.as_ref() {
        Some(Value::Bool(b)) => *b,
        Some(Value::Number(n)) => n.as_f64().is_some_and(|v| v.is_finite() && v > 0.0),
        Some(Value::String(s)) => {
            let t = s.trim();
            !t.is_empty() && t != "0" && !t.eq_ignore_ascii_case("false")
        }
        _ => false,
    };
    from_typed
        || prov.extras.get("coastal").and_then(Value::as_bool) == Some(true)
        || prov
            .extras
            .get("coast_tiles")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            > 0
}

/// Returns authoritative finite provincial infrastructure usage (`prov.usage` ->
/// `extras["infra_usage"]` -> `production_total`, `>= 0.0`; `T-044`).
#[must_use]
pub fn province_infra_usage(prov: &sim_data::ProvinceRecord) -> f64 {
    prov.usage
        .as_ref()
        .and_then(Value::as_f64)
        .or_else(|| prov.extras.get("infra_usage").and_then(Value::as_f64))
        .filter(|v| v.is_finite() && *v >= 0.0)
        .unwrap_or_else(|| {
            prov.production_total
                .filter(|v| v.is_finite() && *v >= 0.0)
                .unwrap_or(0.0)
        })
}

/// Returns `true` when provincial infrastructure usage strictly exceeds available `infra` (`T-044`).
#[must_use]
pub fn province_is_infra_overloaded(prov: &sim_data::ProvinceRecord) -> bool {
    let raw_usage = prov
        .usage
        .as_ref()
        .and_then(Value::as_f64)
        .or_else(|| prov.extras.get("infra_usage").and_then(Value::as_f64))
        .filter(|v| v.is_finite() && *v >= 0.0);
    let infra = prov
        .infra
        .filter(|v| v.is_finite() && *v >= 0.0)
        .unwrap_or(0.0);
    let usage = raw_usage.unwrap_or_else(|| province_infra_usage(prov));
    raw_usage.is_some_and(|u| u > infra + 1e-9) || (prov.infra.is_some() && usage > infra + 1e-9)
}

/// Returns the `1.25x` construction surcharge multiplier when provincial infrastructure is
/// overloaded (`infra_usage > infra`), else `1.0` (`T-044`).
#[must_use]
pub fn province_infra_surcharge_mult(prov: &sim_data::ProvinceRecord) -> f64 {
    if province_is_infra_overloaded(prov) {
        1.25
    } else {
        1.0
    }
}
