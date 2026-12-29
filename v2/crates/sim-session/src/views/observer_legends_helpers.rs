//! World Legends annual series, landmarks, lineages, era modifiers, and Observer Dashboard
//! telemetry helpers split from `observer_god.rs` (`<= 780` LOC, Audits 9 & 10 wire parity).

use serde_json::Value;
use sim_api::view_observer_god::{
    DynastyTenureDto, EraModifierDto, LedgerAnnualSeriesDto, LegendLandmarkDto, LegendLineageDto,
    ObserverPriorHostDto, ObserverRippleLogEntryDto, TopSectSampleDto,
};
use sim_core::{OrdMap, PersonId, PlaceId, SectId};
use sim_data::SectRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use super::observer_god_helpers::{era_label, structured_era_rows};
use super::super::{Lang, len_u32, place_name, sect_name};

fn left_pad_vec<T: Clone>(mut v: Vec<T>, target_len: usize, pad: T) -> Vec<T> {
    if v.len() < target_len {
        let mut out = vec![pad; target_len - v.len()];
        out.append(&mut v);
        out
    } else {
        v
    }
}

fn json_arr<'a>(
    map: &'a serde_json::Map<String, Value>,
    k1: &str,
    k2: &str,
) -> Option<&'a Vec<Value>> {
    map.get(k1).or_else(|| map.get(k2)).and_then(Value::as_array)
}

fn json_vec_i32(map: &serde_json::Map<String, Value>, k1: &str, k2: &str) -> Vec<i32> {
    json_arr(map, k1, k2).map_or_else(Vec::new, |arr| {
        arr.iter()
            .map(|v| {
                v.as_i64()
                    .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f.round() as i64))
                    .map_or(0, |n| n.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32)
            })
            .collect()
    })
}

fn json_vec_u32(map: &serde_json::Map<String, Value>, k1: &str, k2: &str) -> Vec<u32> {
    json_arr(map, k1, k2).map_or_else(Vec::new, |arr| {
        arr.iter()
            .map(|v| {
                v.as_u64()
                    .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f.max(0.0).round() as u64))
                    .map_or(0, |n| n.min(u64::from(u32::MAX)) as u32)
            })
            .collect()
    })
}

fn json_vec_f64_with_default(
    map: &serde_json::Map<String, Value>,
    k1: &str,
    k2: &str,
    default: f64,
) -> Vec<f64> {
    json_arr(map, k1, k2).map_or_else(Vec::new, |arr| {
        arr.iter()
            .map(|v| v.as_f64().filter(|f| f.is_finite()).unwrap_or(default))
            .collect()
    })
}

fn json_vec_str(map: &serde_json::Map<String, Value>, k1: &str, k2: &str) -> Vec<String> {
    json_arr(map, k1, k2).map_or_else(Vec::new, |arr| {
        arr.iter()
            .map(|v| v.as_str().unwrap_or("great_compact").to_owned())
            .collect()
    })
}

fn opt_i32(v: Option<&Value>) -> Option<i32> {
    v.and_then(|x| x.as_i64().or_else(|| x.as_f64().filter(|f| f.is_finite()).map(|f| f.round() as i64)))
        .map(|n| n.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32)
}

fn opt_u32(v: Option<&Value>) -> Option<u32> {
    v.and_then(|x| x.as_u64().or_else(|| x.as_f64().filter(|f| f.is_finite()).map(|f| f.max(0.0).round() as u64)))
        .map(|n| n.min(u64::from(u32::MAX)) as u32)
}

/// Extracts real `annual_series` tracked inside `db.world.w_world_ledgers["annual_series"]`.
/// Left-pads any missing or short columns to `years.len()` (`B#3`, `B#7`).
#[must_use]
pub(crate) fn extract_annual_series(db: &WorldDb) -> Option<LedgerAnnualSeriesDto> {
    let obj = db.world.w_world_ledgers.as_ref()?.get("annual_series")?.as_object()?;
    let years = json_vec_i32(obj, "years", "years");
    let n = years.len();
    if n == 0 {
        return None;
    }
    let living_raw = if obj.contains_key("living_pop") || obj.contains_key("livingPop") {
        json_vec_u32(obj, "living_pop", "livingPop")
    } else {
        json_vec_u32(obj, "living", "living")
    };
    let realm_raw: Vec<Vec<u32>> = json_arr(obj, "realm_counts", "realmCounts").map_or_else(Vec::new, |rows| {
        rows.iter().map(|row| row.as_array().map_or_else(
            || vec![0; 5],
            |cols| cols.iter().map(|v| opt_u32(Some(v)).unwrap_or(0)).collect(),
        )).collect()
    });
    let top_raw: Vec<Vec<TopSectSampleDto>> = json_arr(obj, "top_sects", "topSects").map_or_else(Vec::new, |rows| {
        rows.iter().map(|row| row.as_array().map_or_else(Vec::new, |entries| {
            entries.iter().filter_map(|e| {
                if let Some(t) = e.as_array() {
                    let sid = t.first()?.as_str()?.to_owned();
                    return Some(TopSectSampleDto {
                        sect_name: sect_name(db, Some(&sid)), sect_id: sid,
                        treasury_q100: opt_i32(t.get(1)), members: opt_u32(t.get(2)),
                        power_score: t.get(3).and_then(Value::as_f64).unwrap_or(0.0),
                        regions: opt_u32(t.get(4)),
                    });
                }
                let sid = e.get("sect_id").or_else(|| e.get("sectId"))
                    .or_else(|| e.get("id")).and_then(Value::as_str)?.to_owned();
                let sname = e.get("sect_name").or_else(|| e.get("sectName"))
                    .and_then(Value::as_str).map(str::to_owned)
                    .or_else(|| sect_name(db, Some(&sid)));
                Some(TopSectSampleDto {
                    sect_id: sid, sect_name: sname,
                    power_score: e.get("power_score").or_else(|| e.get("powerScore"))
                        .or_else(|| e.get("score")).and_then(Value::as_f64).unwrap_or(0.0),
                    regions: opt_u32(e.get("regions")),
                    treasury_q100: opt_i32(e.get("treasury_q100").or_else(|| e.get("treasuryQ100"))),
                    members: opt_u32(e.get("members")),
                })
            }).collect()
        })).collect()
    });

    Some(LedgerAnnualSeriesDto {
        years,
        resolution_years: Some(left_pad_vec(json_vec_i32(obj, "resolution_years", "resolutionYears"), n, 1)),
        living_pop: Some(left_pad_vec(living_raw, n, 0)),
        realm_counts: Some(left_pad_vec(realm_raw, n, vec![0; 5])),
        top_sects: Some(left_pad_vec(top_raw, n, Vec::new())),
        money_supply: left_pad_vec(json_vec_f64_with_default(obj, "money_supply", "moneySupply", 0.0), n, 0.0),
        gdp_turnover: left_pad_vec(json_vec_f64_with_default(obj, "gdp_turnover", "gdpTurnover", 0.0), n, 0.0),
        commons_min_cover: left_pad_vec(json_vec_f64_with_default(obj, "commons_min_cover", "commonsMinCover", 2.0), n, 2.0),
        active_wars: Some(left_pad_vec(json_vec_u32(obj, "active_wars", "activeWars"), n, 0)),
        births: Some(left_pad_vec(json_vec_u32(obj, "births", "births"), n, 0)),
        deaths_nat: Some(left_pad_vec(json_vec_u32(obj, "deaths_nat", "deathsNat"), n, 0)),
        deaths_viol: Some(left_pad_vec(json_vec_u32(obj, "deaths_viol", "deathsViol"), n, 0)),
        avg_price_idx: Some(left_pad_vec(json_vec_f64_with_default(obj, "avg_price_idx", "avgPriceIdx", 1.0), n, 1.0)),
        auction_vol: Some(left_pad_vec(json_vec_i32(obj, "auction_vol", "auctionVol"), n, 0)),
        active_arcs: Some(left_pad_vec(json_vec_u32(obj, "active_arcs", "activeArcs"), n, 0)),
        era_ids: Some(left_pad_vec(json_vec_str(obj, "era_ids", "eraIds"), n, "great_compact".to_owned())),
        high_bt_4s: Some(left_pad_vec(json_vec_u32(obj, "high_bt_4s", "highBt4s"), n, 0)),
    })
}

/// Extracts era modifiers from an era record or falls back to canonical archetype modifiers.
#[must_use]
pub(super) fn extract_era_modifiers(era_id: &str, item: Option<&Value>) -> Vec<EraModifierDto> {
    let mut out = Vec::new();
    if let Some(mods) = item.and_then(|v| v.get("modifiers")) {
        match mods {
            Value::Array(arr) => {
                for m in arr {
                    if let Some(key) = m.get("key").and_then(Value::as_str)
                        && let Some(val) = m.get("value").and_then(Value::as_f64)
                    {
                        out.push(EraModifierDto {
                            key: key.to_owned(),
                            label: m.get("label").and_then(Value::as_str).map(str::to_owned),
                            value: val,
                            unit: m.get("unit").and_then(Value::as_str).map(str::to_owned),
                        });
                    }
                }
            }
            Value::Object(map) => {
                for (k, v) in map {
                    if let Some(val) = v.as_f64() {
                        out.push(EraModifierDto {
                            key: k.clone(),
                            label: None,
                            value: val,
                            unit: Some("%".to_owned()),
                        });
                    }
                }
            }
            _ => {}
        }
    }
    if !out.is_empty() {
        return out;
    }
    let defaults: &[(&str, f64)] = match era_id {
        "warring_sects" => &[("war_frequency", 25.0), ("combat_xp", 15.0)],
        "immortal_ascendance" => &[("breakthrough_chance", 10.0), ("cultivation_speed", 15.0)],
        "golden_trade" => &[("trade_volume", 25.0), ("auction_yield", 15.0)],
        "demon_tide" => &[("crisis_pressure", 30.0), ("bounty_reward", 20.0)],
        "waning_qi" => &[("ambient_qi", -15.0), ("herb_growth", -10.0)],
        "great_compact" => &[("diplomatic_stability", 20.0), ("war_frequency", -20.0)],
        _ => &[],
    };
    defaults
        .iter()
        .map(|(k, v)| EraModifierDto {
            key: (*k).to_owned(),
            label: None,
            value: *v,
            unit: Some("%".to_owned()),
        })
        .collect()
}

/// Extracts leader dynasty tenure history for one sect from ledgers or current leader.
#[must_use]
pub(super) fn extract_sect_tenures(
    db: &WorldDb,
    sect: &SectRecord,
    year: i32,
) -> Vec<DynastyTenureDto> {
    let mut out = Vec::new();
    let arr_opt = sect
        .extras
        .get("tenures")
        .and_then(Value::as_array)
        .or_else(|| {
            db.world
                .w_world_ledgers
                .as_ref()
                .and_then(|l| l.get("dynasties").or_else(|| l.get("sect_tenures")))
                .and_then(|d| d.get(&sect.id))
                .and_then(Value::as_array)
        });
    if let Some(arr) = arr_opt {
        for t in arr {
            let leader_id = t
                .get("leader_id")
                .or_else(|| t.get("person_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let leader_name = t
                .get("leader_name")
                .or_else(|| t.get("name"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| {
                    leader_id
                        .as_deref()
                        .and_then(|id| id.parse::<PersonId>().ok())
                        .and_then(|pid| db.people.get(pid))
                        .map(|p| p.name.clone())
                })
                .unwrap_or_else(|| "Unknown".to_owned());
            let start_year = t
                .get("start_year")
                .and_then(Value::as_i64)
                .map_or(sect.founded_year.unwrap_or(i64::from(year)) as i32, |y| {
                    y as i32
                });
            let end_year = t
                .get("end_year")
                .and_then(Value::as_i64)
                .filter(|&y| y > 0)
                .map(|y| y as i32);
            let note = t
                .get("note")
                .or_else(|| t.get("cause"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            out.push(DynastyTenureDto {
                leader_id,
                leader_name,
                start_year,
                end_year,
                note,
            });
        }
    }
    if out.is_empty()
        && let Some(lid) = sect.leader_id.as_deref().filter(|s| !s.is_empty())
    {
        let leader_name = lid
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .map_or_else(|| lid.to_owned(), |p| p.name.clone());
        out.push(DynastyTenureDto {
            leader_id: Some(lid.to_owned()),
            leader_name,
            start_year: sect.founded_year.unwrap_or(i64::from(year)) as i32,
            end_year: sect.fell_year.map(|y| y as i32),
            note: None,
        });
    }
    out
}

/// Collects permanent ruins and scarred landmarks from `w_world_ledgers["ruins"]`.
#[must_use]
pub(super) fn collect_legend_landmarks(db: &WorldDb) -> Vec<LegendLandmarkDto> {
    let mut out = Vec::new();
    let Some(arr) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
    else {
        return out;
    };
    for (idx, r) in arr.iter().enumerate() {
        let id = r
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| format!("ruin_{idx}"));
        let place_id = r
            .get("place_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let name = r
            .get("name")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| place_name(db, place_id.as_deref()))
            .unwrap_or_else(|| id.clone());
        let kind = r
            .get("kind")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let year = r.get("year").and_then(Value::as_i64).map(|y| y as i32);
        let summary = r
            .get("summary")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        out.push(LegendLandmarkDto {
            id,
            name,
            kind,
            year,
            place_id,
            summary,
        });
    }
    out.sort_by(|a, b| b.year.cmp(&a.year).then_with(|| a.id.cmp(&b.id)));
    out.truncate(64);
    out
}

/// Collects top Dao lineages from `w_world_ledgers["dao_lineages"]`.
#[must_use]
pub(super) fn collect_top_lineages(db: &WorldDb) -> Vec<LegendLineageDto> {
    let mut out = Vec::new();
    let Some(obj) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("dao_lineages"))
        .and_then(Value::as_object)
    else {
        return out;
    };
    for (id, val) in obj {
        let Some(m) = val.as_object() else {
            continue;
        };
        let name = m
            .get("name")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(id)
            .to_owned();
        let renown = m
            .get("renown")
            .or_else(|| m.get("tier"))
            .and_then(Value::as_f64);
        let member_count = m
            .get("living_count")
            .and_then(Value::as_u64)
            .map(|n| n.min(u64::from(u32::MAX)) as u32)
            .or_else(|| {
                m.get("members")
                    .and_then(Value::as_array)
                    .map(|a| len_u32(a.len()))
            });
        let sect_id = m
            .get("sect_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty());
        let sect_name = m
            .get("sect_name")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| sect_name(db, sect_id));
        out.push(LegendLineageDto {
            id: id.clone(),
            name,
            renown,
            member_count,
            sect_name,
        });
    }
    out.sort_by(|a, b| {
        b.renown
            .unwrap_or(0.0)
            .total_cmp(&a.renown.unwrap_or(0.0))
            .then_with(|| b.member_count.unwrap_or(0).cmp(&a.member_count.unwrap_or(0)))
            .then_with(|| a.id.cmp(&b.id))
    });
    out.truncate(24);
    out
}

/// Active era metadata bundle for [`sim_api::ObserverDashboardView`].
pub(super) struct ActiveEraInfo {
    pub id: Option<String>,
    pub name: Option<String>,
    pub start_year: Option<i32>,
    pub years_active: Option<i32>,
    pub modifiers: Option<Vec<EraModifierDto>>,
}

/// Resolves active dynamic era details for `ObserverDashboardView`.
#[must_use]
pub(super) fn resolve_active_era_info(db: &WorldDb, year: i32, lang: Lang) -> ActiveEraInfo {
    let Some(ledgers) = db.world.w_world_ledgers.as_ref() else {
        return ActiveEraInfo {
            id: None,
            name: None,
            start_year: None,
            years_active: None,
            modifiers: None,
        };
    };
    let rows = structured_era_rows(ledgers);
    let running_row = rows
        .into_iter()
        .rev()
        .find(|item| {
            item.get("end_year")
                .and_then(Value::as_i64)
                .is_none_or(|y| y <= 0)
        });
    let id = ledgers
        .get("active_era_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            running_row.and_then(|item| {
                item.get("archetype_id")
                    .or_else(|| item.get("era_id"))
                    .or_else(|| item.get("id"))
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            })
        });
    let Some(eid) = id else {
        return ActiveEraInfo {
            id: None,
            name: None,
            start_year: None,
            years_active: None,
            modifiers: None,
        };
    };
    let name = running_row
        .and_then(|r| r.get("name").and_then(Value::as_str))
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| era_label(&eid, lang).to_owned());
    let start_year = running_row
        .and_then(|r| r.get("start_year").and_then(Value::as_i64))
        .or_else(|| ledgers.get("active_era_start_year").and_then(Value::as_i64))
        .map(|y| y as i32)
        .unwrap_or(year);
    let years_active = (year - start_year).max(0);
    let mods = extract_era_modifiers(&eid, running_row);
    ActiveEraInfo {
        id: Some(eid),
        name: Some(name),
        start_year: Some(start_year),
        years_active: Some(years_active),
        modifiers: Some(mods),
    }
}

/// Computes Observer Dashboard telemetry extras (`living_delta`, `climax_arc_count`,
/// `active_auction_count`, `decree_count`, `prior_hosts`, `ripple_log`).
pub(super) struct ObserverTelemetryExtras {
    pub living_delta: i32,
    pub climax_arc_count: u32,
    pub active_auction_count: u32,
    pub decree_count: u32,
    pub prior_hosts: Vec<ObserverPriorHostDto>,
    pub ripple_log: Vec<ObserverRippleLogEntryDto>,
}

#[must_use]
pub(super) fn collect_observer_telemetry(
    db: &WorldDb,
    obs_state: Option<&OrdMap<String, Value>>,
    living_count: u32,
) -> ObserverTelemetryExtras {
    let living_delta = obs_state
        .and_then(|m| m.get("prev_living_count"))
        .and_then(Value::as_i64)
        .map(|prev| (i64::from(living_count) - prev) as i32)
        .or_else(|| {
            let accum = db.world.w_world_ledgers.as_ref()?.get("annual_accum")?;
            let b = accum.get("births").and_then(Value::as_i64).unwrap_or(0);
            let dn = accum.get("deaths_nat").and_then(Value::as_i64).unwrap_or(0);
            let dv = accum.get("deaths_viol").and_then(Value::as_i64).unwrap_or(0);
            Some((b - dn - dv) as i32)
        })
        .unwrap_or(0);

    let climax_arc_count = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| {
            m.get("active")
                .and_then(Value::as_array)
                .filter(|a| !a.is_empty())
                .or_else(|| m.get("arcs").and_then(Value::as_array))
        })
        .map_or(0, |arr| {
            len_u32(
                arr.iter()
                    .filter(|arc| {
                        !crate::views::map_snapshot::is_arc_closed(arc)
                            && (arc.get("stage").and_then(Value::as_i64).unwrap_or(0) >= 2
                                || arc.get("climax_imminent").and_then(Value::as_bool)
                                    == Some(true))
                    })
                    .count(),
            )
        });

    let active_auction_count = len_u32(
        db.auctions
            .iter()
            .filter(|(_, a)| matches!(a.status.as_str(), "announced" | "open" | "live"))
            .count(),
    );

    let mut prior_hosts = Vec::new();
    if let Some(arr) = obs_state
        .and_then(|m| m.get("prior_hosts"))
        .and_then(Value::as_array)
    {
        for h in arr {
            let Some(pid) = h
                .get("person_id")
                .or_else(|| h.get("personId"))
                .or_else(|| h.get("id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let person = pid.parse::<PersonId>().ok().and_then(|id| db.people.get(id));
            let name = h
                .get("name")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| person.map(|p| p.name.clone()))
                .unwrap_or_else(|| pid.to_owned());
            let realm_index = h
                .get("realm_index")
                .or_else(|| h.get("realmIndex"))
                .and_then(Value::as_i64)
                .map(|n| n as i32)
                .or_else(|| person.map(|p| p.realm_index as i32))
                .unwrap_or(0);
            let detached_year = h
                .get("detached_year")
                .or_else(|| h.get("detachedYear"))
                .or_else(|| h.get("year"))
                .and_then(Value::as_i64)
                .map_or(0, |y| y as i32);
            prior_hosts.push(ObserverPriorHostDto {
                person_id: pid.to_owned(),
                name,
                realm_index,
                detached_year,
            });
        }
    }

    let mut ripple_log = Vec::new();
    if let Some(arr) = obs_state
        .and_then(|m| m.get("ripple_log").or_else(|| m.get("interventions")))
        .and_then(Value::as_array)
    {
        for (idx, r) in arr.iter().enumerate() {
            let id = r
                .get("id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .unwrap_or_else(|| format!("ripple_{idx}"));
            let op = r
                .get("op")
                .or_else(|| r.get("kind"))
                .and_then(Value::as_str)
                .unwrap_or("decree")
                .to_owned();
            let summary = r
                .get("summary")
                .or_else(|| r.get("text"))
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            ripple_log.push(ObserverRippleLogEntryDto {
                id,
                year: r.get("year").and_then(Value::as_i64).unwrap_or(0) as i32,
                season: r.get("season").and_then(Value::as_u64).unwrap_or(0) as u32,
                op,
                summary,
                target_id: r
                    .get("target_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                secondary_id: r
                    .get("secondary_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                place_id: r
                    .get("place_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                sect_id: r
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
            });
        }
    }
    if ripple_log.is_empty() {
        let all_events: Vec<_> = db.events.iter().collect();
        for (_, ev) in all_events.into_iter().rev() {
            let is_div = ev.data.as_ref().is_some_and(|d| {
                d.get("divine").and_then(Value::as_bool) == Some(true)
                    || d.get("cause_ref")
                        .and_then(Value::as_str)
                        .is_some_and(|s| s.starts_with("div:"))
            }) || ev
                .event_type
                .as_deref()
                .is_some_and(|t| t.starts_with("divine_") || t.starts_with("god_"));
            if !is_div {
                continue;
            }
            let target_id = ev
                .people
                .first()
                .and_then(Value::as_str)
                .map(str::to_owned);
            let place_id = ev
                .place
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| parse_prefixed_id::<PlaceId>("l", s).is_some())
                .map(str::to_owned);
            let sect_id = ev
                .data
                .as_ref()
                .and_then(|d| d.get("sect_id"))
                .and_then(Value::as_str)
                .filter(|s| s.parse::<SectId>().is_ok())
                .map(str::to_owned);
            ripple_log.push(ObserverRippleLogEntryDto {
                id: ev.id.clone(),
                year: ev.year as i32,
                season: ev.season.max(0) as u32,
                op: ev
                    .event_type
                    .clone()
                    .or_else(|| ev.kind.clone())
                    .unwrap_or_else(|| "divine_decree".to_owned()),
                summary: ev.text.clone(),
                target_id,
                secondary_id: ev
                    .people
                    .get(1)
                    .and_then(Value::as_str)
                    .map(str::to_owned),
                place_id,
                sect_id,
            });
            if ripple_log.len() >= 64 {
                break;
            }
        }
    }
    let decree_count = obs_state
        .and_then(|m| m.get("decree_count"))
        .and_then(Value::as_u64)
        .map_or_else(
            || len_u32(ripple_log.len()),
            |n| n.min(u64::from(u32::MAX)) as u32,
        );

    ObserverTelemetryExtras {
        living_delta,
        climax_arc_count,
        active_auction_count,
        decree_count,
        prior_hosts,
        ripple_log,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn extract_annual_series_exports_all_16_columns_top_sects_and_left_pads() {
        let mut db = WorldDb::new();
        let mut ledgers = OrdMap::new();
        ledgers.insert("annual_series".to_owned(), json!({
            "years": [1200, 1201, 1202],
            "births": [12],
            "avg_price_idx": [1.15],
            "auction_vol": [75.0],
            "active_arcs": [3],
            "era_ids": ["golden_trade"],
            "high_bt_4s": [2],
            "top_sects": [[["s1", 42_000, 38, 1500, 4]]]
        }));
        db.world.w_world_ledgers = Some(ledgers);
        let s = extract_annual_series(&db).expect("annual_series");
        assert_eq!(s.years, vec![1200, 1201, 1202]);
        assert_eq!(s.births, Some(vec![0, 0, 12]));
        assert_eq!(s.avg_price_idx, Some(vec![1.0, 1.0, 1.15]));
        assert_eq!(s.auction_vol, Some(vec![0, 0, 75]));
        assert_eq!(s.active_arcs, Some(vec![0, 0, 3]));
        assert_eq!(s.era_ids, Some(vec!["great_compact".into(), "great_compact".into(), "golden_trade".into()]));
        assert_eq!(s.high_bt_4s, Some(vec![0, 0, 2]));
        assert_eq!(s.commons_min_cover, vec![2.0, 2.0, 2.0]);
        let ts = s.top_sects.expect("top_sects");
        assert_eq!(ts.len(), 3);
        assert!(ts[0].is_empty() && ts[1].is_empty());
        assert_eq!((ts[2][0].sect_id.as_str(), ts[2][0].treasury_q100, ts[2][0].members, ts[2][0].regions), ("s1", Some(42_000), Some(38), Some(4)));
    }
}
