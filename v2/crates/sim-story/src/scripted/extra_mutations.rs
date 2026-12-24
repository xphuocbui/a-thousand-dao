//! Secondary mutation handlers for `world_scripted_events.json` (`place_scar`,
//! `great_project_start`, `trade_partnership`, `royal_marriage`, `technique_dissemination`,
//! `sect_diplomacy`, `region_qi_shift`, `market_shock`, `sect_war_start`, `sect_war_end`,
//! `vassal_loyalty`).

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::GreatProjectRecord;
use sim_data::records_entities::PersonTechRecord;
use sim_state::WorldDb;
use sim_world::provinces::map_change;
use sim_world::sects::wars::{WarRecord, open_war};

use super::mutations::{find_person_by_key, find_sect_by_key};
use crate::cast_life::marriages::can_pair_marry;
use crate::data_cache::enqueue_story_tie_op;

/// Applies array-or-object `region_qi_shift` scoped strictly to `region_id` + top `max_places`.
pub(super) fn apply_region_qi_shift(
    db: &mut WorldDb,
    val: &Value,
    year: i32,
    season: u32,
    ev_id: &str,
) {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for entry in items {
        let Some(reg_cid) = entry
            .get("region_id")
            .or_else(|| entry.get("region"))
            .and_then(Value::as_i64)
        else {
            continue;
        };
        let d_density = entry
            .get("d_density")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .clamp(-0.15, 0.20);
        let mut push = OrdMap::new();
        if let Some(pobj) = entry.get("push").and_then(Value::as_object) {
            for (k, v) in pobj {
                if let Some(f) = v.as_f64() {
                    push.insert(k.clone(), f);
                }
            }
        }
        if d_density.abs() < 1e-9 && push.is_empty() {
            continue;
        }
        let max_places = entry
            .get("max_places")
            .and_then(Value::as_u64)
            .unwrap_or(5)
            .clamp(1, 12) as usize;
        let cause = entry.get("cause").and_then(Value::as_str).unwrap_or(ev_id);
        let target_reg = format!("r{reg_cid}");
        let mut candidates: Vec<(f64, String)> = db
            .places
            .iter()
            .filter(|(_, pl)| {
                pl.region_id.as_deref() == Some(target_reg.as_str()) && pl.qi.is_some()
            })
            .map(|(_, pl)| (pl.density.unwrap_or(1.0), pl.id.clone()))
            .collect();
        candidates.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
        for (_, pl_id) in candidates.into_iter().take(max_places) {
            let _ = map_change::scar(db, &pl_id, d_density, &push, year, season, cause);
        }
    }
}

/// Applies array-or-object `market_shock` entries with explicit `expires_season`.
pub(super) fn apply_market_shocks(db: &mut WorldDb, val: &Value, abs_season: i64) {
    let key = "w_market_shocks".to_owned();
    let mut entry = db.world.extras.get(&key).cloned().unwrap_or_default();
    let mut list = entry
        .get("items")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for item in items {
        let mut s_val = item.clone();
        if let Some(obj) = s_val.as_object_mut() {
            let dur = obj
                .get("duration_seasons")
                .and_then(Value::as_i64)
                .unwrap_or(8);
            obj.insert("expires_season".to_owned(), json!(abs_season + dur));
            list.push(s_val);
        }
    }
    entry.insert("items".to_owned(), Value::Array(list));
    db.world.extras.insert(key, entry);
}

/// Applies array-or-object `sect_war_start` using live schema (`attacker`, `defender`, `goal_kind`, `place`).
pub(super) fn apply_sect_war_start(db: &mut WorldDb, val: &Value, year: i32, season: u32) {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for w in items {
        let a_key = w
            .get("attacker")
            .or_else(|| w.get("a"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let b_key = w
            .get("defender")
            .or_else(|| w.get("b"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let goal = w
            .get("goal_kind")
            .and_then(Value::as_str)
            .unwrap_or("border_clash");
        let target_region = w.get("place").and_then(Value::as_u64).and_then(|cid| {
            sim_state::parse_prefixed_id("l", &format!("l{cid}"))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.clone())
        });
        if let (Some(sa), Some(sb)) = (find_sect_by_key(db, a_key), find_sect_by_key(db, b_key))
            && sa != sb
        {
            open_war(
                db,
                &WarRecord {
                    attacker: sa,
                    defender: sb,
                    goal: goal.to_owned(),
                    target_region,
                    warscore: 0,
                    goal_threshold: 100,
                    started_year: year,
                    started_season: season,
                },
            );
        }
    }
}

/// Applies array-or-object `sect_war_end` removing matching active wars and setting truce relation.
pub(super) fn apply_sect_war_end(db: &mut WorldDb, val: &Value) {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for w in items {
        let a_key = w
            .get("a")
            .or_else(|| w.get("attacker"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let b_key = w
            .get("b")
            .or_else(|| w.get("defender"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if let (Some(sa), Some(sb)) = (find_sect_by_key(db, a_key), find_sect_by_key(db, b_key)) {
            let (as_, bs_) = (sa.to_string(), sb.to_string());
            if let Some(w_wars) = db.world.w_wars.as_mut()
                && let Some(Value::Array(list)) = w_wars.get_mut("wars")
            {
                list.retain(|row| {
                    let wa = row.get("a").and_then(Value::as_str).unwrap_or("");
                    let wd = row.get("d").and_then(Value::as_str).unwrap_or("");
                    !((wa == as_ && wd == bs_) || (wa == bs_ && wd == as_))
                });
            }
            for (src, dst) in [(sa, bs_), (sb, as_)] {
                if let Some(s) = db.sects.get_mut(src) {
                    let mut m = s
                        .relation
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    m.insert(dst, Value::String("truce".to_owned()));
                    s.relation = Some(Value::Object(m));
                }
            }
        }
    }
}

/// Applies array-or-object `vassal_loyalty` (`[{"vassal": "...", "delta": -6}]`).
pub(super) fn apply_vassal_loyalty(db: &mut WorldDb, val: &Value, fallback_sect: Option<&str>) {
    let items: Vec<&Value> = match val.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![val],
    };
    for entry in items {
        let sk = entry
            .get("vassal")
            .or_else(|| entry.get("sect"))
            .and_then(Value::as_str)
            .or(fallback_sect)
            .unwrap_or("");
        let delta = entry
            .get("delta")
            .and_then(Value::as_f64)
            .or_else(|| entry.as_f64())
            .unwrap_or(0.0);
        if !sk.is_empty()
            && let Some(sid) = find_sect_by_key(db, sk)
            && let Some(s) = db.sects.get_mut(sid)
        {
            let cur = s
                .extras
                .get("loyalty")
                .and_then(Value::as_f64)
                .unwrap_or(50.0);
            s.extras
                .insert("loyalty".to_owned(), json!((cur + delta).clamp(0.0, 100.0)));
        }
    }
}

/// Applies `place_scar`, `great_project_start`, `trade_partnership`, `royal_marriage`,
/// `technique_dissemination`, and `sect_diplomacy` directly to live world state.
pub(super) fn apply_rich_world_mutations(
    db: &mut WorldDb,
    mutations: &OrdMap<String, Value>,
    year: i32,
    season: u32,
    abs_season: i64,
    ev_id: &str,
) {
    if let Some(val) = mutations.get("place_scar") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for sc in items {
            let Some(cid) = sc.get("place").and_then(Value::as_u64) else {
                continue;
            };
            let pl_id = format!("l{cid}");
            let d_density = sc.get("d_density").and_then(Value::as_f64).unwrap_or(-0.04);
            let cause = sc.get("cause").and_then(Value::as_str).unwrap_or(ev_id);
            let mut push = OrdMap::new();
            if let Some(po) = sc.get("push").and_then(Value::as_object) {
                for (k, v) in po {
                    if let Some(f) = v.as_f64() {
                        push.insert(k.clone(), f);
                    }
                }
            }
            let _ = map_change::scar(db, &pl_id, d_density, &push, year, season, cause);
        }
    }
    if let Some(val) = mutations.get("great_project_start") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for gp in items {
            let Some(cid) = gp.get("place").and_then(Value::as_u64) else {
                continue;
            };
            let pl_id = format!("l{cid}");
            if db.great_projects.contains_key(&pl_id) {
                continue;
            }
            let kind = gp
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("thien_the");
            let cause = gp.get("cause").and_then(Value::as_str).unwrap_or(ev_id);
            let mut rec = GreatProjectRecord {
                id: pl_id.clone(),
                place_id: pl_id.clone(),
                kind: kind.to_owned(),
                stage: 0,
                ..GreatProjectRecord::default()
            };
            rec.extras.insert("cause".to_owned(), json!(cause));
            if let Some(sk) = gp.get("sect").and_then(Value::as_str) {
                rec.extras.insert("patron_sect".to_owned(), json!(sk));
            }
            db.great_projects.insert(pl_id, rec);
        }
    }
    if let Some(val) = mutations.get("trade_partnership") {
        apply_market_shocks(db, val, abs_season);
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for tp in items {
            apply_pairwise_sect_change(db, tp, Some("pact"), 12.0);
        }
    }
    if let Some(val) = mutations.get("sect_diplomacy") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for d in items {
            let rel = d.get("relation").and_then(Value::as_str);
            let att_d = d
                .get("attitude_delta")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            apply_pairwise_sect_change(db, d, rel, att_d);
        }
    }
    if let Some(val) = mutations.get("royal_marriage") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for rm in items {
            let sa_k = rm.get("spouse_a").and_then(Value::as_str).unwrap_or("");
            let sb_k = rm.get("spouse_b").and_then(Value::as_str).unwrap_or("");
            let guard_player = rm
                .get("respect_player_guardrail")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            let player_id = guard_player.then(|| db.ledger.player_id()).flatten();
            if let (Some(pa), Some(pb)) =
                (find_person_by_key(db, sa_k), find_person_by_key(db, sb_k))
                && can_pair_marry(db, pa, pb, player_id)
            {
                let (as_, bs_) = (pa.to_string(), pb.to_string());
                if let Some(p) = db.people.get_mut(pa) {
                    p.spouse_id = Some(bs_);
                    p.marital_status = Some("married".to_owned());
                }
                if let Some(p) = db.people.get_mut(pb) {
                    p.spouse_id = Some(as_);
                    p.marital_status = Some("married".to_owned());
                }
                enqueue_story_tie_op(db, "pinned", pa, pb, 0, abs_season, "royal_marriage");
            }
            if rm.get("end_war").and_then(Value::as_bool).unwrap_or(false) {
                let mut pair = rm.clone();
                if let Some(o) = pair.as_object_mut() {
                    if let Some(a) = o.get("sect_a").cloned() {
                        o.insert("a".to_owned(), a);
                    }
                    if let Some(b) = o.get("sect_b").cloned() {
                        o.insert("b".to_owned(), b);
                    }
                }
                apply_sect_war_end(db, &pair);
            }
            let att_d = rm
                .get("attitude_delta")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let rel = rm
                .get("set_pact")
                .and_then(Value::as_bool)
                .filter(|&b| b)
                .map(|_| "pact");
            let mut s_pair = json!({});
            if let Some(o) = s_pair.as_object_mut() {
                if let Some(a) = rm.get("sect_a") {
                    o.insert("a".to_owned(), a.clone());
                }
                if let Some(b) = rm.get("sect_b") {
                    o.insert("b".to_owned(), b.clone());
                }
            }
            apply_pairwise_sect_change(db, &s_pair, rel, att_d);
        }
    }
    if let Some(val) = mutations.get("technique_dissemination") {
        let items: Vec<&Value> = val
            .as_array()
            .map(|a| a.iter().collect())
            .unwrap_or_else(|| vec![val]);
        for td in items {
            let tid = td.get("tech_id").and_then(Value::as_str).unwrap_or("");
            if tid.is_empty() {
                continue;
            }
            let layer = td.get("layer").and_then(Value::as_i64).unwrap_or(1);
            let max_rec = td.get("recipients").and_then(Value::as_u64).unwrap_or(5) as usize;
            let mut recipients: Vec<PersonId> = Vec::new();
            if let Some(inv_k) = td.get("inventor").and_then(Value::as_str)
                && let Some(pid) = find_person_by_key(db, inv_k)
            {
                recipients.push(pid);
            }
            if let Some(sk) = td.get("sect").and_then(Value::as_str)
                && let Some(sid) = find_sect_by_key(db, sk)
            {
                for &pid in db.by_sect(sid) {
                    if recipients.len() >= max_rec {
                        break;
                    }
                    if !recipients.contains(&pid) && db.people.get(pid).is_some_and(|p| p.alive) {
                        recipients.push(pid);
                    }
                }
            }
            for pid in recipients {
                if let Some(p) = db.people.get_mut(pid) {
                    let key = tid.to_owned();
                    if !p.techniques.contains_key(&key) {
                        p.techniques.insert(
                            key,
                            PersonTechRecord {
                                id: Some(tid.to_owned()),
                                level: Some(layer),
                                source: Some("dissemination".to_owned()),
                                ..PersonTechRecord::default()
                            },
                        );
                    }
                }
            }
        }
    }
}

fn apply_pairwise_sect_change(db: &mut WorldDb, val: &Value, relation: Option<&str>, delta: f64) {
    let a_key = val.get("a").and_then(Value::as_str).unwrap_or("");
    let b_key = val.get("b").and_then(Value::as_str).unwrap_or("");
    if let (Some(sa), Some(sb)) = (find_sect_by_key(db, a_key), find_sect_by_key(db, b_key))
        && sa != sb
    {
        let (as_, bs_) = (sa.to_string(), sb.to_string());
        for (src, dst) in [(sa, bs_), (sb, as_)] {
            if let Some(s) = db.sects.get_mut(src) {
                if delta.abs() > 1e-9 {
                    let mut att = s
                        .attitude
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    let cur = att.get(&dst).and_then(Value::as_f64).unwrap_or(0.0);
                    att.insert(dst.clone(), json!((cur + delta).clamp(-100.0, 100.0)));
                    s.attitude = Some(Value::Object(att));
                }
                if let Some(rel_str) = relation {
                    let mut m = s
                        .relation
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    m.insert(dst, Value::String(rel_str.to_owned()));
                    s.relation = Some(Value::Object(m));
                }
            }
        }
    }
}
