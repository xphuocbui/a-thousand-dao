//! Conversion from `sim_data::GameData` (`cast_life_events.json`) into runtime arrival and
//! courtship definitions, extracted from `cast_life::arrivals` to keep every file `<= 780` LOC.

use sim_data::{DataVal, GameData};

use crate::cast_life::arrivals::{CastArrivalDef, CourtshipArcDef, CourtshipStageRuntime};
use crate::data_cache::realm_slug_to_index;

/// Converts `gd.cast_life_events` (`16` timed arrivals, `12` courtships) into runtime defs.
#[must_use]
pub fn convert_cast_life(gd: &GameData) -> (Vec<CastArrivalDef>, Vec<CourtshipArcDef>) {
    let arrivals = gd
        .cast_life_events
        .timed_arrivals
        .iter()
        .map(|a| {
            let trig = a.fields.get("trigger");
            let year_min = trig
                .and_then(|t| t.get("year_min"))
                .and_then(DataVal::as_i64)
                .map_or(1200, |y| y as i32);
            let or_pool_refill_below = trig
                .and_then(|t| t.get("or_pool_refill_below"))
                .and_then(DataVal::as_i64);
            let personality = a
                .fields
                .get("personality")
                .or_else(|| a.fields.get("traits").and_then(|t| t.get("personality")))
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let gained_traits = a
                .fields
                .get("traits")
                .and_then(|t| t.get("gained"))
                .or_else(|| a.fields.get("gained_traits"))
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(|v| {
                            v.as_str().or_else(|| {
                                v.get("id")
                                    .or_else(|| v.get("trait"))
                                    .and_then(DataVal::as_str)
                            })
                        })
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let techniques = a
                .fields
                .get("techniques")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(|v| {
                            v.as_str().or_else(|| {
                                v.get("id")
                                    .or_else(|| v.get("tech"))
                                    .and_then(DataVal::as_str)
                            })
                        })
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let bio_vi = a
                .fields
                .get("bio_vi")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let bio_en = a
                .fields
                .get("bio_en")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let year_max = trig
                .and_then(|t| t.get("year_max"))
                .and_then(DataVal::as_i64)
                .map_or(year_min, |y| (y as i32).max(year_min));
            let season = trig
                .and_then(|t| t.get("season"))
                .and_then(DataVal::as_i64)
                .and_then(|s| (s >= 0).then(|| s.clamp(0, 3) as u32));
            let read_flags = |key: &str| -> Vec<String> {
                trig.and_then(|t| t.get(key))
                    .and_then(DataVal::as_list)
                    .map(|l| {
                        l.iter()
                            .filter_map(DataVal::as_str)
                            .map(str::to_owned)
                            .collect()
                    })
                    .unwrap_or_default()
            };
            let set_world_flags = a
                .fields
                .get("set_world_flags")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let clear_world_flags = a
                .fields
                .get("clear_world_flags")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let romance_open = a
                .fields
                .get("romance_open")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            let home_continent_id = a.home.as_i64();
            let loc_id = home_continent_id.map(|cid| format!("l{cid}"));
            let stage = i64::from(a.stage).clamp(0, 3);
            let gender = (!a.gender.trim().is_empty()).then(|| a.gender.clone());
            let romanceable = a.romanceable;
            let rank = (!a.rank.trim().is_empty()).then(|| a.rank.clone());
            let thien_phu = a
                .fields
                .get("thien_phu")
                .and_then(DataVal::as_map)
                .map(|m| {
                    let get = |k: &str| m.get(k).and_then(DataVal::as_f64).unwrap_or(50.0);
                    sim_data::records_entities::ThienPhuRecord {
                        ngo_tinh: get("ngo_tinh"),
                        can_cot: get("can_cot"),
                        than_hon: get("than_hon"),
                        dao_tam: get("dao_tam"),
                        mi_luc: get("mi_luc"),
                        khi_van: get("khi_van"),
                        nghi_luc: get("nghi_luc"),
                    }
                });
            let canonical_dao = a
                .fields
                .get("canonical_dao")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let dao_facet = a
                .fields
                .get("dao_facet")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let ties_add = a
                .fields
                .get("ties_add")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .map(crate::events::convert::dataval_to_json)
                        .collect()
                })
                .unwrap_or_default();
            let headline_en = a
                .fields
                .get("headline_en")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let headline_vi = a
                .fields
                .get("headline_vi")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            CastArrivalDef {
                cast_key: a.cast_key.clone(),
                name: if !a.name.is_empty() {
                    a.name.clone()
                } else {
                    a.name_en.clone()
                },
                year: year_min,
                year_max,
                season,
                realm_index: realm_slug_to_index(&a.realm),
                stage,
                sect_id: (!a.sect.is_empty()).then(|| a.sect.clone()),
                location_id: loc_id,
                home_continent_id,
                requires_flags: read_flags("requires_flags"),
                forbidden_flags: read_flags("forbidden_flags"),
                gender,
                romanceable,
                romance_open,
                rank,
                born_offset_years: a.born_offset_years,
                or_pool_refill_below,
                personality,
                gained_traits,
                techniques,
                name_en: a.name_en.clone(),
                bio_vi,
                bio_en,
                thien_phu,
                canonical_dao,
                dao_facet,
                set_world_flags,
                clear_world_flags,
                ties_add,
                headline_en,
                headline_vi,
            }
        })
        .collect();
    let courtships = gd
        .cast_life_events
        .courtship_arcs
        .iter()
        .map(|c| {
            let start_year = c
                .stages
                .iter()
                .filter_map(|st| st.min_year)
                .min()
                .unwrap_or(1205);
            let stages = c
                .stages
                .iter()
                .map(|st| {
                    let mut set_wf = Vec::new();
                    let mut clear_wf = Vec::new();
                    let mut max_year = None;
                    for br in &st.branches {
                        if max_year.is_none() {
                            max_year = br
                                .get("max_year")
                                .and_then(DataVal::as_i64)
                                .map(|y| y as i32);
                        }
                        if let Some(arr) =
                            br.get("stage_set_world_flags").and_then(DataVal::as_list)
                        {
                            for f in arr.iter().filter_map(DataVal::as_str) {
                                if !set_wf.iter().any(|x| x == f) {
                                    set_wf.push(f.to_owned());
                                }
                            }
                        }
                        if let Some(arr) =
                            br.get("stage_clear_world_flags").and_then(DataVal::as_list)
                        {
                            for f in arr.iter().filter_map(DataVal::as_str) {
                                if !clear_wf.iter().any(|x| x == f) {
                                    clear_wf.push(f.to_owned());
                                }
                            }
                        }
                    }
                    CourtshipStageRuntime {
                        min_year: st.min_year,
                        max_year,
                        min_friend: st.min_friend,
                        min_seasons_since_prev: st.min_seasons_since_prev,
                        requires_flags: st.requires_flags.clone(),
                        requires_any_flags: st.requires_any_flags.clone(),
                        forbidden_flags: st.forbidden_flags.clone(),
                        set_world_flags: set_wf,
                        clear_world_flags: clear_wf,
                        branches: st
                            .branches
                            .iter()
                            .map(crate::events::convert::dataval_to_json)
                            .collect(),
                    }
                })
                .collect();
            CourtshipArcDef {
                id: c.id.clone(),
                actor_a: c.actor_a.clone(),
                actor_b: c.actor_b.clone(),
                sect_a: c.sect_a.clone(),
                sect_b: c.sect_b.clone(),
                start_year,
                total_stages: (c.stages.len() as u32).max(1),
                protected_romance_flags: c.protected_romance_flags.clone(),
                stages,
            }
        })
        .collect();
    (arrivals, courtships)
}

/// Hydrates `lifespan`, `max_tu_vi`, `gained_traits`, starter `techniques`, and combat power
/// on a newly arrived timed cast NPC (`RC4A-P2-16` / `cast_life_engine.gd:746-816`).
pub(super) fn hydrate_arrived_person(
    db: &mut sim_state::WorldDb,
    pid: sim_core::PersonId,
    arr: &CastArrivalDef,
    abs_season: i64,
) {
    let cached = crate::data_cache::story_data();
    let rules = &cached.facts.rules;
    let realm_life = cached.facts.realm_lifespan(arr.realm_index);
    let max_tv = rules
        .realms
        .iter()
        .nth(arr.realm_index.max(0) as usize)
        .and_then(|(_, _, r)| r.bottleneck_bar)
        .filter(|v| *v > 0.0)
        .unwrap_or(230.0);
    if let Some(p) = db.people.get_mut(pid) {
        p.extras
            .insert("lifespan".to_owned(), serde_json::json!(realm_life));
        p.extras
            .insert("max_tu_vi".to_owned(), serde_json::json!(max_tv));
        for tr in &arr.gained_traits {
            if !tr.is_empty() {
                crate::data_cache::grant_person_trait(p, tr, true, None, abs_season);
            }
        }
    }
    let layer = (arr.stage.clamp(0, 3) + 1).max(1);
    for tid in &arr.techniques {
        if !tid.is_empty() {
            crate::scripted::grant_or_upgrade_tech_pub(db, pid, tid, layer, "cast_arrival");
        }
    }
    let needs_starter_tech = db.people.get(pid).is_some_and(|p| p.techniques.is_empty())
        && !rules.items_cong_phap.templates.is_empty();
    if needs_starter_tech {
        let want_tier = (arr.realm_index + 1).clamp(1, 5);
        let mut cands: Vec<&str> = rules
            .items_cong_phap
            .templates
            .iter()
            .filter(|(_, _, t)| i64::from(t.tier) <= want_tier)
            .map(|(_, k, _)| k)
            .collect();
        if cands.is_empty() {
            cands = rules
                .items_cong_phap
                .templates
                .iter()
                .map(|(_, k, _)| k)
                .collect();
        }
        cands.sort();
        if !cands.is_empty() {
            let mut rng = sim_core::GodotPcg32::keyed_str(&format!(
                "cast_arr_tech:{}:{abs_season}",
                arr.cast_key
            ));
            let tid = cands[rng.rand_bounded(cands.len() as u32) as usize];
            crate::scripted::grant_or_upgrade_tech_pub(db, pid, tid, layer, "cast_arrival");
        }
    }
    if !rules.dao_do_map.nodes.is_empty() {
        let _ = sim_world::build_gen::refresh_power(db, pid, rules);
    }
}
