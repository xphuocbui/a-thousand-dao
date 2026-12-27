//! Scenario effect execution (`set_world_flags`, `grant_traits`, `grant_gear`, `ties_add`,
//! `market_shock`, `sect_relations`) extracted from `cast_life::scenarios` to keep files <= 780 LOC.

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId, SectId};
use sim_data::{DataVal, EventFlagRecord};
use sim_state::WorldDb;

use crate::data_cache::{StoryTieOpts, enqueue_story_tie_op_opts};
use crate::events::convert::dataval_to_json;
use crate::events::effects_artifact::{AuthoredArtifactSpec, build_authored_artifact_item};

pub(super) fn apply_scenario_effects(
    db: &mut WorldDb,
    actors: &[PersonId],
    effects: &OrdMap<String, DataVal>,
    outcome_id: &str,
    year: i32,
    season: u32,
    abs_season: i64,
) {
    if let Some(DataVal::List(flags)) = effects.get("set_world_flags") {
        for f in flags.iter().filter_map(DataVal::as_str) {
            db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:world|{f}"),
                kind: "flag".to_owned(),
                scope_id: "world".to_owned(),
                name: f.to_owned(),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..EventFlagRecord::default()
            });
        }
    }
    if let Some(DataVal::List(flags)) = effects.get("clear_world_flags") {
        for f in flags.iter().filter_map(DataVal::as_str) {
            db.event_store.remove_flag(&format!("flag:world|{f}"));
        }
    }
    if let Some(DataVal::List(traits)) = effects.get("grant_traits") {
        let default_perm = effects.get("permanent").and_then(DataVal::as_bool);
        for tr in traits {
            let entries: Vec<(usize, String, Option<bool>, Option<i64>)> = match tr {
                DataVal::Str(s) => vec![(0usize, s.clone(), default_perm, None)],
                DataVal::Map(m) => {
                    let idx = m
                        .get("actor_idx")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(0)
                        .max(0) as usize;
                    let permanent = m
                        .get("permanent")
                        .and_then(DataVal::as_bool)
                        .or(default_perm);
                    let ttl = m
                        .get("expires_seasons")
                        .or_else(|| m.get("ttl_seasons"))
                        .and_then(DataVal::as_i64);
                    let mut list = Vec::new();
                    if let Some(ts) = m.get("trait").and_then(DataVal::as_str) {
                        list.push((idx, ts.to_owned(), permanent, ttl));
                    }
                    if let Some(DataVal::List(arr)) = m.get("traits") {
                        for item in arr.iter().filter_map(DataVal::as_str) {
                            list.push((idx, item.to_owned(), permanent, ttl));
                        }
                    }
                    list
                }
                _ => Vec::new(),
            };
            for (idx, ts, permanent, ttl) in entries {
                if ts.is_empty() {
                    continue;
                }
                let Some(&pid) = actors.get(idx) else {
                    continue;
                };
                if let Some(p) = db.people.get_mut(pid) {
                    crate::data_cache::grant_person_trait_with_gd(
                        p, None, &ts, permanent, ttl, abs_season,
                    );
                }
            }
        }
    }
    if let Some(gear) = effects.get("grant_gear") {
        let gv = dataval_to_json(gear);
        let list: Vec<&Value> = match gv.as_array() {
            Some(arr) => arr.iter().collect(),
            None => vec![&gv],
        };
        let rules = &crate::data_cache::story_data().facts.rules;
        for (item_idx, item) in list.into_iter().enumerate() {
            let idx = item.get("actor_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
            let Some(&owner) = actors.get(idx).or_else(|| actors.first()) else {
                continue;
            };
            if db.items_by_owner(&owner.to_string()).len() >= 64 {
                continue;
            }
            let realm = db.people.get(owner).map_or(0, |p| p.realm_index);
            let mut lrng =
                GodotPcg32::keyed_str(&format!("cl_gear:{year}:{season}:{owner}:{item_idx}"));
            let spec = AuthoredArtifactSpec {
                base: item.get("base").and_then(Value::as_str),
                named: item.get("named").and_then(Value::as_str),
                element: item.get("element").and_then(Value::as_str),
                grade: item.get("grade").and_then(Value::as_i64),
                tier: item.get("tier").and_then(Value::as_i64),
                name_en: item.get("name_en").and_then(Value::as_str),
                name_vi: item.get("name_vi").and_then(Value::as_str),
                authored_scripted: true,
                require_valid_base: true,
            };
            let _ = build_authored_artifact_item(db, Some(rules), &mut lrng, owner, &spec, realm);
        }
    }
    if let Some(DataVal::List(ties)) = effects.get("ties_add") {
        for t in ties {
            let a_i = t.get("a_idx").and_then(DataVal::as_i64).unwrap_or(0).max(0) as usize;
            let b_i = t.get("b_idx").and_then(DataVal::as_i64).unwrap_or(1).max(0) as usize;
            let delta = t.get("delta").and_then(DataVal::as_i64).unwrap_or(10);
            let kind = t.get("kind").and_then(DataVal::as_str).unwrap_or("friend");
            let allow_vow_break = t
                .get("allow_vow_break")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            let allow_taboo = t
                .get("allow_taboo")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            if let (Some(&pa), Some(&pb)) = (actors.get(a_i), actors.get(b_i))
                && pa != pb
            {
                let norm = kind.strip_prefix("pin_").unwrap_or(kind);
                let allowed = match norm {
                    "dao_lu" => crate::cast_life::marriages::can_pair_marry_ex(
                        db,
                        pa,
                        pb,
                        db.ledger.player_id(),
                        allow_vow_break,
                    ),
                    "ket_nghia" => {
                        let has_dl = sim_world::ties::ties_ops::has_pin(db, pa, pb, "dao_lu")
                            || db.people.get(pa).is_some_and(|p| {
                                p.spouse_id.as_deref() == Some(pb.to_string().as_str())
                            });
                        let has_sd = sim_world::ties::ties_ops::has_pin(db, pa, pb, "su_do")
                            || sim_world::ties::ties_ops::has_pin(db, pa, pb, "kin");
                        !has_dl && !has_sd
                    }
                    "su_do" => {
                        let has_dl = sim_world::ties::ties_ops::has_pin(db, pa, pb, "dao_lu")
                            || db.people.get(pa).is_some_and(|p| {
                                p.spouse_id.as_deref() == Some(pb.to_string().as_str())
                            });
                        let has_kn = sim_world::ties::ties_ops::has_pin(db, pa, pb, "ket_nghia")
                            || sim_world::ties::ties_ops::has_pin(db, pa, pb, "kin");
                        let ties_cfg = sim_world::ties::ties_ops::TiesConfig::default();
                        let hostile = db
                            .tie_by_pair(pa, pb)
                            .and_then(|tid| db.ties.get(tid))
                            .is_some_and(|t| {
                                t.feud
                                    .as_ref()
                                    .and_then(Value::as_object)
                                    .is_some_and(|f| !f.is_empty())
                                    || (t
                                        .soft
                                        .as_ref()
                                        .and_then(|s| s.get("kind"))
                                        .and_then(Value::as_str)
                                        == Some("enmity")
                                        && sim_world::ties::ties_ops::soft_level(
                                            &ties_cfg, t, abs_season,
                                        ) > 0)
                            });
                        !has_dl && !has_kn && !hostile
                    }
                    _ => true,
                };
                if allowed {
                    if norm == "dao_lu" {
                        crate::story_facts::set_synchronous_dao_lu(db, pa, pb);
                    }
                    let default_deed = outcome_id == "dispute" && norm != "friend";
                    let deed = t
                        .get("deed")
                        .and_then(DataVal::as_bool)
                        .unwrap_or(default_deed);
                    enqueue_story_tie_op_opts(
                        db,
                        kind,
                        pa,
                        pb,
                        StoryTieOpts {
                            strength: delta,
                            abs_season,
                            cause_kind: "cast_scenario",
                            allow_taboo,
                            authored: true,
                            allow_vow_break,
                            deed,
                        },
                    );
                }
            }
        }
    }
    if let Some(shock) = effects.get("market_shock") {
        let sv = dataval_to_json(shock);
        let items: Vec<Value> = match sv {
            Value::Array(arr) => arr,
            other => vec![other],
        };
        for mut item in items {
            let mut fallback_mk: Option<String> = None;
            if let Some(obj) = item.as_object_mut()
                && obj
                    .get("sect")
                    .and_then(Value::as_str)
                    .is_none_or(str::is_empty)
            {
                let target_pid = obj
                    .get("actor_idx")
                    .and_then(Value::as_u64)
                    .and_then(|idx| actors.get(idx as usize).copied())
                    .or_else(|| actors.first().copied());
                if let Some(pid) = target_pid
                    && let Some(p) = db.people.get(pid)
                {
                    if let Some(sid) = p.sect_id.as_deref().filter(|s| !s.is_empty()) {
                        obj.insert("sect".to_owned(), Value::String(sid.to_owned()));
                    } else if let Some(loc) = p.location_id.as_deref()
                        && let Some(reg_id) = crate::data_cache::parse_place_id_any(loc)
                            .and_then(|pl| db.places.get(pl))
                            .and_then(|pl| pl.region_id.as_deref())
                    {
                        let mk_id = sim_world::economy::world_economy::market_of_region(db, reg_id);
                        if !mk_id.is_empty() && db.markets.contains_key(&mk_id) {
                            fallback_mk = Some(mk_id);
                        }
                    }
                }
            }
            crate::scripted::apply_market_shock_scoped(
                db,
                &item,
                abs_season,
                fallback_mk.as_deref(),
                4,
                true,
            );
        }
    }
    if let Some(DataVal::List(rels)) = effects.get("sect_relations") {
        let resolve_sect = |r: &DataVal, key_f: &str, idx_f: &str| -> Option<SectId> {
            if let Some(sk) = r
                .get(key_f)
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
            {
                return db
                    .sects
                    .iter()
                    .find(|(_, s)| s.key == sk || s.id == sk)
                    .map(|(i, _)| i);
            }
            let idx = r.get(idx_f).and_then(DataVal::as_i64)?.max(0) as usize;
            db.people
                .get(*actors.get(idx)?)
                .and_then(sim_data::PersonRecord::parsed_sect_id)
        };
        type ResolvedRel = (SectId, SectId, Option<f64>, Option<String>, i64);
        let resolved_rels: Vec<ResolvedRel> = rels
            .iter()
            .filter_map(|r| {
                let a = resolve_sect(r, "a", "a_idx")?;
                let b = resolve_sect(r, "b", "b_idx")?;
                if a == b {
                    return None;
                }
                let delta = r.get("delta").and_then(DataVal::as_f64);
                let st = r
                    .get("state")
                    .or_else(|| r.get("relation"))
                    .and_then(DataVal::as_str)
                    .map(str::to_owned);
                let truce_s = r
                    .get("truce_seasons")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(sim_world::sects::wars::DEFAULT_TRUCE_SEASONS);
                Some((a, b, delta, st, truce_s))
            })
            .collect();
        for (a, b, delta, st_owned, truce_s) in resolved_rels {
            let st = st_owned.as_deref();
            if st == Some("war") {
                sim_world::sects::wars::open_war(
                    db,
                    &sim_world::sects::wars::WarRecord {
                        attacker: a,
                        defender: b,
                        goal: "region".to_owned(),
                        target_region: None,
                        warscore: 0,
                        goal_threshold: 100,
                        started_year: year,
                        started_season: season,
                    },
                );
                if let Some(d) = delta {
                    crate::scripted::apply_pairwise_sect_change_ex(
                        db,
                        &a.to_string(),
                        &b.to_string(),
                        d,
                        0.0,
                        None,
                        None,
                    );
                }
            } else {
                let truce_opt = (st == Some("truce")).then_some(truce_s);
                crate::scripted::apply_pairwise_sect_change_ex(
                    db,
                    &a.to_string(),
                    &b.to_string(),
                    delta.unwrap_or(0.0),
                    0.0,
                    st,
                    truce_opt,
                );
            }
        }
    }
}
