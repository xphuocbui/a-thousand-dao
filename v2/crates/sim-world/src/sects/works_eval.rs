//! Candidate valuation, scoring, pinning, and order placement for `sects::works`.
//!
//! Mirrors `src/gameplay/sects/sect_works.gd` and `assets/data/map_works.json`.

use std::sync::Mutex;

use serde_json::Value;
use sim_core::{OrdMap, PlaceId, ProvinceId, SectId, gmath};
use sim_data::{DataVal, GameData, ProvinceRecord};
use sim_state::{WorldDb, parse_prefixed_id};

#[path = "works_order.rs"]
mod order;
pub use self::order::{matches_pinned_work, place_work_order};

use crate::provinces::buildings::{
    BuildingKindDef, building_config, building_slots_cap, province_site_values,
};
use crate::sects::economy::{SectEconomyConfig, free_levels_all};

/// Parsed `map_works.json` + `province_buildings.json` knobs for `SectWorks`.
#[derive(Debug, Clone)]
pub struct SectWorksKnobs {
    pub density_value_per_member: f64,
    pub builds_per_season: usize,
    pub log_builds: bool,
    pub save_seasons_max: f64,
    pub save_payback_max: f64,
    pub access_value_share: f64,
    pub track_surcharge: f64,
    pub repair_frac: f64,
    pub kinds: OrdMap<String, WorkKindEvalMeta>,
}

/// Evaluation metadata for one province building kind.
#[derive(Debug, Clone)]
pub struct WorkKindEvalMeta {
    pub kind_id: String,
    pub name_vi: String,
    pub group: String,
    pub track: String,
    pub is_permanent: bool,
    pub live: bool,
    pub element: bool,
    pub acts: String,
    pub sites: Vec<String>,
    pub needs_water: bool,
    pub cost_lt: f64,
    pub growth: f64,
    pub seasons: i64,
    pub infra: f64,
    pub value_per_member: f64,
    pub work_stat: String,
    pub work_per_level: f64,
    pub cap_b: f64,
}

/// One ranked candidate building construction, upgrade, or repair.
#[derive(Debug, Clone)]
pub struct WorkCandidate {
    pub province_id: ProvinceId,
    pub province_str: String,
    /// Existing building identifier (`id` in Array layout or map key in Object layout); empty for new build.
    pub building_ref: String,
    pub kind: String,
    pub name_vi: String,
    pub track: String,
    pub level: i64,
    pub cost: f64,
    pub value: f64,
    pub score: f64,
    pub is_repair: bool,
    pub build_seasons: i64,
    pub infra: f64,
    pub cap_b: f64,
}

fn fallback_work_stat(work_id: &str) -> (&'static str, f64) {
    match work_id {
        "worked_mine" => ("production", 0.1),
        "vein_dressing" => ("production", 0.03),
        "sect_array" => ("density", 0.1),
        "spirit_grove" => ("density", 0.02),
        "qi_channel" => ("share", 2.0),
        _ => ("", 0.0),
    }
}

fn infer_work_id_from_kind(kind_id: &str) -> &'static str {
    match kind_id {
        "mine_works" | "hunting_lodge" | "spirit_fields" => "worked_mine",
        "vein_dressing" => "vein_dressing",
        "gathering_array" => "sect_array",
        "spirit_grove" => "spirit_grove",
        "qi_channel" => "qi_channel",
        _ => "",
    }
}

static WORKS_KNOBS_CACHE: Mutex<Option<(usize, SectWorksKnobs)>> = Mutex::new(None);

/// Seeds cached [`SectWorksKnobs`] from loaded [`GameData`] so `resolve(None)` on live seasonal
/// ticks uses full `province_buildings.json` & `map_works.json` definitions (`RC15-3B-P3-05`).
pub fn init_works_knobs_from_gd(gd: &GameData) {
    let key = std::ptr::from_ref(gd) as usize;
    let knobs = SectWorksKnobs::resolve(Some(gd));
    if let Ok(mut guard) = WORKS_KNOBS_CACHE.lock() {
        *guard = Some((key, knobs));
    }
}

impl SectWorksKnobs {
    /// Loads `SectWorksKnobs` from `gd` when supplied, else cached `GameData` knobs or defaults.
    #[must_use]
    pub fn resolve(gd: Option<&GameData>) -> Self {
        if gd.is_none()
            && let Ok(guard) = WORKS_KNOBS_CACHE.lock()
            && let Some((_, ref cached)) = *guard
        {
            return cached.clone();
        }
        let mut knobs = Self {
            density_value_per_member: 2.0,
            builds_per_season: 2,
            log_builds: true,
            save_seasons_max: 8.0,
            save_payback_max: 80.0,
            access_value_share: 0.3,
            track_surcharge: 2.0,
            repair_frac: 0.5,
            kinds: OrdMap::new(),
        };
        let mut work_stats: OrdMap<String, (String, f64)> = OrdMap::new();
        if let Some(gd) = gd {
            if let Some(ts) = gd
                .map_works
                .config
                .get("track_surcharge")
                .and_then(DataVal::as_f64)
            {
                knobs.track_surcharge = ts.max(1.0);
            }
            if let Some(sw) = gd.map_works.config.get("sects") {
                if let Some(v) = sw.get("density_value_per_member").and_then(DataVal::as_f64) {
                    knobs.density_value_per_member = v.max(0.0);
                }
                if let Some(v) = sw.get("builds_per_season").and_then(DataVal::as_i64) {
                    knobs.builds_per_season = v.max(1) as usize;
                }
                if let Some(v) = sw.get("log_builds").and_then(DataVal::as_bool) {
                    knobs.log_builds = v;
                }
                if let Some(v) = sw.get("save_seasons_max").and_then(DataVal::as_f64) {
                    knobs.save_seasons_max = v.max(0.0);
                }
                if let Some(v) = sw.get("save_payback_max").and_then(DataVal::as_f64) {
                    knobs.save_payback_max = v.max(0.0);
                }
                if let Some(v) = sw.get("access_value_share").and_then(DataVal::as_f64) {
                    knobs.access_value_share = v.max(0.0);
                }
            }
            for (wid, wval) in gd.map_works.works.iter() {
                let stat = wval
                    .get("stat")
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned();
                let per_lv = wval
                    .get("per_level")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
                work_stats.insert(wid.clone(), (stat, per_lv));
            }
            if let Some(rf) = gd
                .province_buildings
                .config
                .get("repair_frac")
                .and_then(DataVal::as_f64)
            {
                knobs.repair_frac = rf.clamp(0.0, 1.0);
            }
            if !gd.province_buildings.kinds.is_empty() {
                for (kid, kd) in gd.province_buildings.kinds.iter() {
                    let work_id = kd.get("work").and_then(DataVal::as_str).unwrap_or("");
                    let (wstat, wper) = if !work_id.is_empty() {
                        work_stats.get(work_id).cloned().unwrap_or_else(|| {
                            let (s, p) = fallback_work_stat(work_id);
                            (s.to_owned(), p)
                        })
                    } else {
                        (String::new(), 0.0)
                    };
                    let track = kd
                        .get("track")
                        .and_then(DataVal::as_str)
                        .or_else(|| {
                            gd.map_works
                                .works
                                .get(work_id)
                                .and_then(|w| w.get("track"))
                                .and_then(DataVal::as_str)
                        })
                        .unwrap_or("holdings")
                        .to_owned();
                    let sites: Vec<String> = match kd.get("sites") {
                        Some(DataVal::List(list)) => list
                            .iter()
                            .filter_map(DataVal::as_str)
                            .map(str::to_owned)
                            .collect(),
                        _ => Vec::new(),
                    };
                    knobs.kinds.insert(
                        kid.clone(),
                        WorkKindEvalMeta {
                            kind_id: kid.clone(),
                            name_vi: kd
                                .get("name_vi")
                                .and_then(DataVal::as_str)
                                .unwrap_or(kid.as_str())
                                .to_owned(),
                            group: kd
                                .get("group")
                                .and_then(DataVal::as_str)
                                .unwrap_or("")
                                .to_owned(),
                            track,
                            is_permanent: kd.get("kind").and_then(DataVal::as_str)
                                == Some("permanent"),
                            live: kd.get("live").and_then(DataVal::as_bool).unwrap_or(false),
                            element: kd
                                .get("element")
                                .and_then(DataVal::as_bool)
                                .unwrap_or(false),
                            acts: kd
                                .get("acts")
                                .and_then(DataVal::as_str)
                                .unwrap_or("province")
                                .to_owned(),
                            sites,
                            needs_water: kd.get("needs").and_then(DataVal::as_str) == Some("water"),
                            cost_lt: kd.get("cost_lt").and_then(DataVal::as_f64).unwrap_or(0.0),
                            growth: kd.get("growth").and_then(DataVal::as_f64).unwrap_or(2.0),
                            seasons: kd.get("seasons").and_then(DataVal::as_i64).unwrap_or(1),
                            infra: kd.get("infra").and_then(DataVal::as_f64).unwrap_or(0.0),
                            value_per_member: kd
                                .get("value_per_member")
                                .and_then(DataVal::as_f64)
                                .unwrap_or(0.0),
                            work_stat: wstat,
                            work_per_level: wper,
                            cap_b: kd.get("cap_b").and_then(DataVal::as_f64).unwrap_or(0.0),
                        },
                    );
                }
            }
        }
        if knobs.kinds.is_empty() {
            let bcfg = building_config();
            for (kid, def) in bcfg.kinds.iter() {
                knobs
                    .kinds
                    .insert(kid.clone(), meta_from_building_def(kid, def));
            }
        }
        knobs
    }
}

fn meta_from_building_def(kid: &str, def: &BuildingKindDef) -> WorkKindEvalMeta {
    let work_id = infer_work_id_from_kind(kid);
    let (wstat, wper) = fallback_work_stat(work_id);
    // Exact `province_buildings.json:255-405` seat-hall valuation & build duration (`RC3B-P1-14`).
    let (value_per_member, seasons) = match kid {
        "alchemy_hall" | "artifact_forge" | "talisman_hall" | "formation_hall" => (0.1, 1),
        "scripture_pavilion" => (0.05, 2),
        "meditation_chamber" => (0.15, 1),
        "recruitment_hall" => (0.05, 1),
        _ => (0.0, 1),
    };
    WorkKindEvalMeta {
        kind_id: kid.to_owned(),
        name_vi: if def.name_vi.is_empty() {
            kid.to_owned()
        } else {
            def.name_vi.clone()
        },
        group: def.group.clone(),
        track: def.track.clone(),
        is_permanent: def.kind == "permanent",
        live: def.live,
        element: kid == "qi_channel",
        acts: def.acts.clone(),
        sites: def.sites.clone(),
        needs_water: def.needs == "water",
        cost_lt: def.cost_lt,
        growth: def.growth,
        seasons,
        infra: def.infra,
        value_per_member,
        work_stat: wstat.to_owned(),
        work_per_level: wper,
        cap_b: def.cap_b,
    }
}

/// Computes build seasons for a province building (`province_buildings.gd:496-498`).
#[must_use]
pub fn build_seasons_for(meta: &WorkKindEvalMeta, level: i64) -> i64 {
    let lv = level.max(1);
    if meta.is_permanent {
        (meta.seasons.max(1) * lv).max(1)
    } else {
        1 + lv / 3
    }
}

fn prov_has_water(prov: &ProvinceRecord) -> bool {
    let coast_ok = match prov.coast.as_ref() {
        Some(Value::Bool(b)) => *b,
        Some(Value::Number(n)) => n.as_f64().unwrap_or(0.0) > 0.0,
        Some(Value::String(s)) => !s.is_empty() && s != "0" && s != "false",
        _ => false,
    };
    coast_ok || prov.river_tiles.unwrap_or(0) > 0
}

fn prov_slots_cap(prov: &ProvinceRecord) -> i64 {
    prov.slots
        .as_ref()
        .and_then(Value::as_i64)
        .filter(|&s| s > 0)
        .unwrap_or_else(|| building_slots_cap(prov))
}

fn prov_prod_total(prov: &ProvinceRecord) -> f64 {
    if let Some(pt) = prov.production_total
        && pt >= 0.0
    {
        return pt;
    }
    prov.production_value
        .as_ref()
        .and_then(Value::as_object)
        .map_or(0.0, |m| {
            m.values().filter_map(Value::as_f64).sum::<f64>().max(0.0)
        })
}

struct ExistingBuilding {
    ref_key: String,
    state: String,
    level: i64,
    ruined: bool,
}

fn group_province_buildings(prov: &ProvinceRecord) -> (i64, OrdMap<String, Vec<ExistingBuilding>>) {
    let mut standing = 0_i64;
    let mut by_kind: OrdMap<String, Vec<ExistingBuilding>> = OrdMap::new();
    match prov.buildings.as_ref() {
        Some(Value::Array(arr)) => {
            for (idx, v) in arr.iter().enumerate() {
                let Some(obj) = v.as_object() else {
                    continue;
                };
                let st = obj
                    .get("state")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                if st == "cancelled" {
                    continue;
                }
                standing += 1;
                let kind = obj
                    .get("kind")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let ref_key = obj
                    .get("id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map_or_else(|| format!("#{idx}"), str::to_owned);
                let lv = obj.get("level").and_then(Value::as_i64).unwrap_or(0);
                let ruined =
                    st == "ruined" || obj.get("ruined").and_then(Value::as_bool).unwrap_or(false);
                let row = ExistingBuilding {
                    ref_key,
                    state: st,
                    level: lv,
                    ruined,
                };
                if let Some(list) = by_kind.get_mut(&kind) {
                    list.push(row);
                } else {
                    by_kind.insert(kind, vec![row]);
                }
            }
        }
        Some(Value::Object(map)) => {
            for (map_key, v) in map {
                let Some(obj) = v.as_object() else {
                    continue;
                };
                let st = obj
                    .get("state")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                if st == "cancelled" {
                    continue;
                }
                standing += 1;
                let kind = obj
                    .get("kind")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .unwrap_or(map_key.as_str())
                    .to_owned();
                let lv = obj.get("level").and_then(Value::as_i64).unwrap_or(0);
                let ruined =
                    st == "ruined" || obj.get("ruined").and_then(Value::as_bool).unwrap_or(false);
                let row = ExistingBuilding {
                    ref_key: map_key.clone(),
                    state: st,
                    level: lv,
                    ruined,
                };
                if let Some(list) = by_kind.get_mut(&kind) {
                    list.push(row);
                } else {
                    by_kind.insert(kind, vec![row]);
                }
            }
        }
        _ => {}
    }
    (standing, by_kind)
}

struct ProvEvalCtx<'a> {
    pid: ProvinceId,
    prov_str: &'a str,
    standing: i64,
    slots_cap: i64,
    has_water: bool,
    by_kind: &'a OrdMap<String, Vec<ExistingBuilding>>,
}

fn eval_one_candidate(
    knobs: &SectWorksKnobs,
    free_by_track: &OrdMap<String, i32>,
    pctx: &ProvEvalCtx<'_>,
    meta: &WorkKindEvalMeta,
    val: f64,
) -> Option<WorkCandidate> {
    if val <= 0.0 || meta.cost_lt <= 0.0 {
        return None;
    }
    let mut ruined_ref: Option<(String, i64)> = None;
    let mut lowest_ref: Option<(String, i64)> = None;
    if let Some(list) = pctx.by_kind.get(&meta.kind_id) {
        for b in list {
            if b.state == "building" {
                return None;
            }
            if b.ruined && ruined_ref.is_none() {
                ruined_ref = Some((b.ref_key.clone(), b.level.max(1)));
            }
            let take = match lowest_ref.as_ref() {
                None => true,
                Some((prev_id, prev_lv)) => {
                    b.level < *prev_lv || (b.level == *prev_lv && b.ref_key < *prev_id)
                }
            };
            if take {
                lowest_ref = Some((b.ref_key.clone(), b.level));
            }
        }
    }
    let is_repair = ruined_ref.is_some();
    let (building_ref, lv) = if let Some((rref, rlv)) = ruined_ref {
        (rref, rlv)
    } else if let Some((lref, llv)) = lowest_ref {
        (lref, llv + 1)
    } else {
        if pctx.standing >= pctx.slots_cap || (meta.needs_water && !pctx.has_water) {
            return None;
        }
        (String::new(), 1)
    };
    let flv = i64::from(free_by_track.get(&meta.track).copied().unwrap_or(0));
    let sur = if lv <= flv {
        1.0
    } else {
        gmath::pow(knobs.track_surcharge, (lv - flv) as f64)
    };
    let bprice = if lv == 1 {
        meta.cost_lt
    } else {
        meta.cost_lt * gmath::pow(meta.growth, (lv - 1) as f64)
    };
    let base_rounded = gmath::floor(bprice * sur + 0.5);
    let cost = base_rounded * if is_repair { knobs.repair_frac } else { 1.0 };
    if cost <= 0.0 {
        return None;
    }
    let eff_val = if is_repair { val * (lv as f64) } else { val };
    let score = eff_val / cost;
    Some(WorkCandidate {
        province_id: pctx.pid,
        province_str: pctx.prov_str.to_owned(),
        building_ref,
        kind: meta.kind_id.clone(),
        name_vi: meta.name_vi.clone(),
        track: meta.track.clone(),
        level: lv,
        cost,
        value: eff_val,
        score,
        is_repair,
        build_seasons: build_seasons_for(meta, lv),
        infra: meta.infra,
        cap_b: meta.cap_b,
    })
}

/// Evaluates and ranks all live building candidates across `payer_provs` for `sect_id`.
#[must_use]
pub fn collect_work_candidates(
    cfg: &SectEconomyConfig,
    knobs: &SectWorksKnobs,
    db: &WorldDb,
    sect_id: SectId,
    payer_provs: &[ProvinceId],
    only_kind: Option<&str>,
    member_count: usize,
) -> Vec<WorkCandidate> {
    let Some(sect) = db.sects.get(sect_id) else {
        return Vec::new();
    };
    let seat_place = sect.hq_place_id.as_deref().unwrap_or("");
    let seat_vid = if !seat_place.is_empty() {
        parse_prefixed_id::<PlaceId>("l", seat_place)
            .and_then(|pl_id| db.places.get(pl_id))
            .and_then(|pl| pl.province_id.as_deref())
            .unwrap_or("")
            .to_owned()
    } else {
        String::new()
    };
    let free_by_track = free_levels_all(cfg, db, sect_id);
    let mut out = Vec::new();
    for &pid in payer_provs {
        let Some(prov) = db.provinces.get(pid) else {
            continue;
        };
        let vid = prov.id.as_str();
        let own_seat = if !seat_vid.is_empty() {
            vid == seat_vid
        } else {
            !seat_place.is_empty() && prov.places.iter().any(|p| p == seat_place)
        };
        let access = prov.access.unwrap_or(1.0);
        let need_infra = prov.kind.as_deref() == Some("settlement") && access < 1.0;
        let site_vals = province_site_values(db, prov);
        let all_site_v = site_vals.get("__all__").copied().unwrap_or(0.0);
        if all_site_v <= 0.0 && !own_seat && !need_infra {
            continue;
        }
        let (standing, by_kind) = group_province_buildings(prov);
        let slots_cap = prov_slots_cap(prov);
        if standing >= slots_cap && by_kind.is_empty() {
            continue;
        }
        let has_water = prov_has_water(prov);
        let prod_tot = prov_prod_total(prov);
        let usage = prov.usage.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
        let inv_usage = 1.0 / usage.max(1e-9);
        let gap_acc = (1.0 - access).max(0.0);

        for (kid, meta) in knobs.kinds.iter() {
            if !meta.live || meta.element {
                continue;
            }
            if let Some(req_k) = only_kind
                && kid.as_str() != req_k
            {
                continue;
            }
            let val = if meta.work_stat == "production" {
                if all_site_v <= 0.0 {
                    0.0
                } else if meta.acts == "all_sites" {
                    all_site_v * meta.work_per_level
                } else if meta.acts == "sites" {
                    let s: f64 = meta
                        .sites
                        .iter()
                        .map(|sk| site_vals.get(sk).copied().unwrap_or(0.0))
                        .sum();
                    s * meta.work_per_level
                } else {
                    0.0
                }
            } else if meta.work_stat == "density" {
                if own_seat && member_count > 0 {
                    meta.work_per_level * knobs.density_value_per_member * (member_count as f64)
                } else {
                    0.0
                }
            } else if meta.infra > 0.0 {
                if need_infra && prod_tot > 0.0 {
                    prod_tot * gap_acc.min(meta.infra * inv_usage) * knobs.access_value_share
                } else {
                    0.0
                }
            } else if meta.value_per_member > 0.0 {
                if own_seat && member_count > 0 {
                    meta.value_per_member * (member_count as f64)
                } else {
                    0.0
                }
            } else {
                0.0
            };
            let pctx = ProvEvalCtx {
                pid,
                prov_str: vid,
                standing,
                slots_cap,
                has_water,
                by_kind: &by_kind,
            };
            if let Some(cand) = eval_one_candidate(knobs, &free_by_track, &pctx, meta, val) {
                out.push(cand);
            }
        }
    }
    out.sort_by(|a, b| {
        b.score
            .total_cmp(&a.score)
            .then_with(|| a.province_str.cmp(&b.province_str))
            .then_with(|| a.kind.cmp(&b.kind))
    });
    out
}
