//! Forced world cycle execution, god-mode player flags, and achievement evaluation.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

/// Normalizes canonical v1 storyteller preset IDs and legacy aliases (`RC05-P0-15`).
pub(crate) fn normalize_storyteller_preset(preset: &str) -> Option<&'static str> {
    match preset.trim().to_ascii_lowercase().as_str() {
        "standard" | "story" | "classic" | "balanced" => Some("standard"),
        "peaceful_dao" | "peaceful" => Some("peaceful_dao"),
        "turbulent_jianghu" | "turbulent" => Some("turbulent_jianghu"),
        "cataclysmic_chaos" | "chaotic" => Some("cataclysmic_chaos"),
        "sandbox" => Some("sandbox"),
        "custom" => Some("custom"),
        _ => None,
    }
}

/// Returns per-dial `[min, max]` bounds from `gd.observer_mode.storyteller_rules.bounds`
/// (fallback to canonical `observer_mode.json` bounds, `RC5B-P1-10`).
pub(crate) fn storyteller_dial_bounds(gd: Option<&GameData>, key: &str) -> (f64, f64) {
    if let Some(arr) = gd
        .and_then(|d| d.observer_mode.storyteller_rules.get("bounds"))
        .and_then(DataVal::as_map)
        .and_then(|b| b.get(key))
        .and_then(DataVal::as_list)
        && arr.len() >= 2
        && let (Some(lo), Some(hi)) = (arr[0].as_f64(), arr[1].as_f64())
        && lo.is_finite()
        && hi.is_finite()
        && lo <= hi
    {
        return (lo, hi);
    }
    match key {
        "arc_tempo_mult" | "crisis_freq_mult" => (0.5, 2.5),
        _ => (0.5, 2.0),
    }
}

/// Builds a canonical `world:w_storyteller_rules` record from `gd.observer_mode.storyteller_rules`
/// with fallback to live `observer_mode.json` values (`RC5B-P1-10`).
pub(crate) fn storyteller_rules_for_preset_with_gd(
    gd: Option<&GameData>,
    preset: &str,
) -> OrdMap<String, Value> {
    let canonical = normalize_storyteller_preset(preset).unwrap_or("standard");
    let (fb_mort, fb_bt, fb_qi, fb_war, fb_arc, fb_crisis, fb_bypass) = match canonical {
        "peaceful_dao" => (0.7, 1.15, 1.15, 0.5, 0.85, 0.5, false),
        "turbulent_jianghu" => (1.25, 1.1, 1.0, 1.45, 1.5, 1.45, false),
        "cataclysmic_chaos" => (1.75, 1.35, 1.3, 2.0, 2.2, 2.4, false),
        "sandbox" => (1.0, 1.0, 1.0, 1.0, 1.0, 1.0, true),
        _ => (1.0, 1.0, 1.0, 1.0, 1.0, 1.0, false),
    };
    let pmap = gd
        .and_then(|d| d.observer_mode.storyteller_rules.get("presets"))
        .and_then(DataVal::as_map)
        .and_then(|ps| ps.get(canonical))
        .and_then(DataVal::as_map);
    let read_f = |k: &str, fb: f64| {
        pmap.and_then(|m| m.get(k))
            .and_then(DataVal::as_f64)
            .filter(|v| v.is_finite())
            .unwrap_or(fb)
    };
    let bypass = pmap
        .and_then(|m| m.get("bypass_caps"))
        .and_then(DataVal::as_bool)
        .unwrap_or(fb_bypass);
    let mut map = OrdMap::new();
    map.insert(
        "id".to_owned(),
        Value::String("w_storyteller_rules".to_owned()),
    );
    map.insert("preset".to_owned(), Value::String(canonical.to_owned()));
    map.insert(
        "mortality_mult".to_owned(),
        json!(read_f("mortality_mult", fb_mort)),
    );
    map.insert(
        "breakthrough_mult".to_owned(),
        json!(read_f("breakthrough_mult", fb_bt)),
    );
    map.insert("qi_mult".to_owned(), json!(read_f("qi_mult", fb_qi)));
    map.insert("war_mult".to_owned(), json!(read_f("war_mult", fb_war)));
    map.insert(
        "arc_tempo_mult".to_owned(),
        json!(read_f("arc_tempo_mult", fb_arc)),
    );
    map.insert(
        "crisis_freq_mult".to_owned(),
        json!(read_f("crisis_freq_mult", fb_crisis)),
    );
    map.insert("bypass_caps".to_owned(), Value::Bool(bypass));
    map
}

/// Builds a canonical `world:w_storyteller_rules` record matching live `observer_mode.json`.
pub(crate) fn storyteller_rules_for_preset(preset: &str) -> OrdMap<String, Value> {
    storyteller_rules_for_preset_with_gd(None, preset)
}

pub(super) fn consume_god_mode_player_flags(
    db: &mut WorldDb,
    _session: &mut SessionState,
    pid: PersonId,
    _year: i32,
    _season: u32,
    _abs_s: i64,
) {
    // RC14-5B-11: Never write a broken `lead_b: ""` arc from `forced_arc_family` (`sim-story`
    // `arcs.rs:455` consumes `forced_arc_family` on NPCs cleanly; clear any stray flag on player).
    if let Some(p) = db.people.get_mut(pid) {
        if p.is_player {
            p.extras.shift_remove("forced_arc_family");
        }
        // Clear legacy `tribulation_queued` flag without fabricating a choices-less reward modal.
        p.extras.shift_remove("tribulation_queued");
    }
}

fn eval_achievement_condition(
    db: &WorldDb,
    gd: &GameData,
    session: &SessionState,
    person: &sim_data::PersonRecord,
    cond: &OrdMap<String, DataVal>,
) -> bool {
    match cond.get("type").and_then(DataVal::as_str).unwrap_or("") {
        "realm" => {
            let target = cond.get("realm").and_then(DataVal::as_str).unwrap_or("");
            let Some((idx, _, _)) = gd.realms.iter().find(|(_, _, r)| r.id == target) else {
                return false;
            };
            if person.realm_index < idx.index() as i64 {
                return false;
            }
            if let Some(max_age) = cond.get("max_age").and_then(DataVal::as_f64)
                && person.age > max_age
            {
                return false;
            }
            if let Some(min_el) = cond.get("min_elements").and_then(DataVal::as_i64) {
                let els = person
                    .linh_can
                    .as_ref()
                    .and_then(|lc| lc.get("elements")?.as_object())
                    .map_or(0_i64, |m| {
                        m.values()
                            .filter(|v| v.as_f64().unwrap_or(0.0) > 0.0)
                            .count() as i64
                    });
                if els < min_el {
                    return false;
                }
            }
            true
        }
        "age" => person.age >= cond.get("age").and_then(DataVal::as_f64).unwrap_or(100.0),
        "skill" => {
            let sk = cond.get("skill").and_then(DataVal::as_str).unwrap_or("");
            let lv = cond.get("level").and_then(DataVal::as_i64).unwrap_or(99);
            !sk.is_empty()
                && person
                    .skills
                    .as_ref()
                    .and_then(|m| m.get(sk))
                    .is_some_and(|e| e.level >= lv)
        }
        "formation" => {
            let need = cond.get("level").and_then(DataVal::as_i64).unwrap_or(99);
            let mut lv_max = 0_i64;
            if let Some(obj) = person.formations.as_ref().and_then(Value::as_object) {
                for v in obj.values() {
                    let lv = v
                        .as_i64()
                        .or_else(|| v.get("level").and_then(Value::as_i64))
                        .unwrap_or(0);
                    lv_max = lv_max.max(lv);
                }
            }
            for d in &person.known_diagrams {
                // RC15-5B-39: legacy string ids count as level 1; objects carry `level`.
                let lv = d
                    .get("level")
                    .and_then(Value::as_i64)
                    .or_else(|| d.as_str().map(|_| 1));
                if let Some(lv) = lv {
                    lv_max = lv_max.max(lv);
                }
            }
            lv_max >= need
        }
        "abode_grade" => {
            person.abode_grade.unwrap_or(0)
                >= cond.get("grade").and_then(DataVal::as_i64).unwrap_or(99)
        }
        "dao_do" => {
            let mut has_clause = false;
            let mut uniq = person.tree_nodes.clone();
            uniq.sort();
            uniq.dedup();
            if let Some(need_nodes) = cond.get("nodes").and_then(DataVal::as_i64) {
                has_clause = true;
                if (uniq.len() as i64) < need_nodes {
                    return false;
                }
            }
            if let Some(need_ks) = cond.get("keystones").and_then(DataVal::as_i64) {
                has_clause = true;
                let ks = uniq
                    .iter()
                    .filter(|&&nid| {
                        gd.dao_do_map
                            .nodes
                            .iter()
                            .any(|nd| nd.id == nid && nd.kind == "keystone")
                    })
                    .count() as i64;
                if ks < need_ks {
                    return false;
                }
            }
            has_clause
        }
        "beasts" => {
            let need = cond.get("count").and_then(DataVal::as_i64).unwrap_or(1);
            let owned = db
                .living()
                .iter()
                .filter(|&&id| {
                    db.people.get(id).is_some_and(|b| {
                        b.is_beast && b.owner_id.as_deref() == Some(person.id.as_str())
                    })
                })
                .count() as i64;
            owned >= need
        }
        "insect_colonies" => {
            let need = cond.get("count").and_then(DataVal::as_i64).unwrap_or(1);
            let cnt = person
                .insect_colonies
                .as_ref()
                .and_then(Value::as_array)
                .map_or(0, Vec::len) as i64;
            cnt >= need
        }
        "bien_di" => {
            let cnt = person
                .linh_can
                .as_ref()
                .and_then(|lc| lc.get("variants")?.as_object())
                .map_or(0, |m| {
                    m.values()
                        .filter(|v| v.as_f64().unwrap_or(0.0) > 0.0)
                        .count()
                });
            cnt >= cond
                .get("count")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(0) as usize
        }
        "ranking" => {
            if cond.get("list").and_then(DataVal::as_str) != Some("van_dinh") {
                return false;
            }
            let max_rank = cond.get("max_rank").and_then(DataVal::as_i64).unwrap_or(0);
            let Some(p_r) = db
                .ratings
                .get(&person.id)
                .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev))
            else {
                return false;
            };
            let better = db
                .living()
                .iter()
                .filter(|&&id| {
                    db.people.get(id).is_some_and(|o| !o.is_beast)
                        && db
                            .ratings
                            .get(&id.to_string())
                            .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev))
                            .is_some_and(|rv| rv > p_r)
                })
                .count() as i64;
            better < max_rank
        }
        "continue_generation" => {
            let need = cond.get("min_gen").and_then(DataVal::as_i64).unwrap_or(99);
            session.playthrough_mode == "continue" && session.fated_continue_generation >= need
        }
        "root_tier_mastery" => {
            let Some(req_tiers) = cond.get("tiers").and_then(DataVal::as_list) else {
                return false;
            };
            let Some(arr) = session
                .knowledge
                .get(&"hoa_than_root_tiers".to_owned())
                .or_else(|| person.extras.get("hoa_than_root_tiers"))
                .and_then(Value::as_array)
            else {
                return false;
            };
            !req_tiers.is_empty()
                && req_tiers.iter().all(|req| {
                    req.as_i64()
                        .is_some_and(|t| arr.iter().any(|x| x.as_i64() == Some(t)))
                })
        }
        "milestone" | "event" => {
            let ms = cond
                .get("milestone")
                .or_else(|| cond.get("event"))
                .and_then(DataVal::as_str)
                .unwrap_or("");
            !ms.is_empty()
                && person
                    .player_milestones
                    .as_ref()
                    .and_then(|v| v.get(ms))
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
        }
        _ => false,
    }
}

pub(super) fn evaluate_achievements(
    db: &mut WorldDb,
    gd: &GameData,
    session: &SessionState,
    pid: PersonId,
    person: &sim_data::PersonRecord,
) {
    if gd.meta_achievements.achievements.is_empty()
        || session.cheated
        || matches!(session.playthrough_mode.as_str(), "observer" | "sandbox")
        || person.birth_mode.as_deref() != Some("thien_dinh")
    {
        return;
    }
    let mut unlocked: Vec<String> = person
        .extras
        .get("achievements_unlocked")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let mut changed = false;
    for (_, _, ach) in gd.meta_achievements.achievements.iter() {
        if unlocked.contains(&ach.id) {
            continue;
        }
        if ach.one_life
            && (session.playthrough_mode != "one_life"
                || session.death_reloaded
                || session.playthrough_id.is_empty())
        {
            continue;
        }
        if ach.requires_tribulation && !session.tribulation_enabled {
            continue;
        }
        if eval_achievement_condition(db, gd, session, person, &ach.condition) {
            unlocked.push(ach.id.clone());
            changed = true;
        }
    }
    if changed && let Some(p) = db.people.get_mut(pid) {
        p.extras.insert(
            "achievements_unlocked".to_owned(),
            Value::Array(unlocked.into_iter().map(Value::String).collect()),
        );
    }
}

/// Closes every ACTIVE `w_npc_arcs["active"]` arc involving `target` as `FALLBACK_RESOLVED` with
/// `fallback_reason: "actor_possessed"` (closed history in `"arcs"` is never deleted), bumps the
/// lifetime `closed_total`, releases ONLY claims/pointers belonging to the closed arc, writes
/// `pair_cooldowns` from `npc_emergent_arcs.json:pair_arc_cooldown_seasons` and caps
/// `recent_closed_ids` at 64 (`RC15-5B-04`, `IC-W15-M3-01`).
pub(crate) fn release_possessed_npc_arcs(
    db: &mut WorldDb,
    claims: &mut sim_world::ActorClaims,
    year: i32,
    season: u32,
    target: PersonId,
    gd: Option<&GameData>,
) {
    let spy = i64::from(super::helpers::seasons_per_year(gd)).max(1);
    let cooldown = gd
        .and_then(|d| d.npc_emergent_arcs.config.get("pair_arc_cooldown_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(40);
    let abs_s = i64::from(year) * spy + i64::from(season);
    let target_s = target.to_string();
    let mut closed: Vec<(String, Vec<String>)> = Vec::new();
    let mut pairs: Vec<(String, String)> = Vec::new();
    let mut mirrors: Vec<Value> = Vec::new();
    let Some(map) = db.world.w_npc_arcs.as_mut() else {
        return;
    };
    if let Some(Value::Array(active)) = map.get_mut("active") {
        let mut keep = Vec::with_capacity(active.len());
        for v in active.drain(..) {
            let Some(obj) = v.as_object() else {
                keep.push(v);
                continue;
            };
            let role_vals: Vec<&str> = obj
                .get("roles")
                .and_then(Value::as_object)
                .map(|r| r.values().filter_map(Value::as_str).collect())
                .unwrap_or_default();
            let lead = |key: &str| {
                obj.get(key)
                    .or_else(|| obj.get("roles").and_then(|r| r.get(key)))
                    .and_then(Value::as_str)
                    .unwrap_or("")
            };
            let (la, lb) = (lead("lead_a"), lead("lead_b"));
            if la != target_s && lb != target_s && !role_vals.iter().any(|r| *r == target_s) {
                keep.push(v);
                continue;
            }
            let aid = obj
                .get("arc_id")
                .or_else(|| obj.get("id"))
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let mut actors: Vec<String> = vec![target_s.clone()];
            for a in [la, lb].into_iter().chain(role_vals) {
                if !a.is_empty() && !actors.iter().any(|x| x == a) {
                    actors.push(a.to_owned());
                }
            }
            if !la.is_empty() && !lb.is_empty() && la != lb {
                let (lo, hi) = if la <= lb { (la, lb) } else { (lb, la) };
                pairs.push((lo.to_owned(), hi.to_owned()));
            }
            let mut mirror = obj.clone();
            mirror.insert("id".to_owned(), Value::String(aid.clone()));
            mirror.insert("arc_id".to_owned(), Value::String(aid.clone()));
            mirror.insert("state".to_owned(), json!("FALLBACK_RESOLVED"));
            mirror.insert("fallback_reason".to_owned(), json!("actor_possessed"));
            mirrors.push(Value::Object(mirror));
            closed.push((aid, actors));
        }
        *active = keep;
    }
    if closed.is_empty() {
        return;
    }
    let mut archive: Vec<Value> = map
        .get("arcs")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    for m in mirrors {
        let mid = m
            .get("arc_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        archive.retain(|a| {
            let id = a
                .get("arc_id")
                .or_else(|| a.get("id"))
                .and_then(Value::as_str);
            id != Some(mid.as_str())
        });
        archive.push(m);
    }
    if archive.len() > 64 {
        archive.drain(0..archive.len() - 64);
    }
    map.insert("arcs".to_owned(), Value::Array(archive));
    let mut to_release: Vec<String> = Vec::new();
    if let Some(Value::Object(ac)) = map.get_mut("actor_claims") {
        for (aid, actors) in &closed {
            for a in actors {
                let owned = ac
                    .get(a)
                    .and_then(|e| e.get("ref_id"))
                    .and_then(Value::as_str)
                    == Some(aid.as_str());
                if owned || *a == target_s {
                    ac.remove(a);
                    to_release.push(a.clone());
                }
            }
        }
    }
    if !pairs.is_empty() {
        let mut cds = map
            .get("pair_cooldowns")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        for (lo, hi) in pairs {
            cds.insert(format!("{lo}|{hi}"), json!(abs_s + cooldown));
        }
        map.insert("pair_cooldowns".to_owned(), Value::Object(cds));
    }
    let mut recent: Vec<Value> = map
        .get("recent_closed_ids")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut total = map
        .get("closed_total")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0);
    for (aid, _) in &closed {
        let val = Value::String(aid.clone());
        if !recent.contains(&val) {
            recent.push(val);
            total += 1;
        }
    }
    if recent.len() > 64 {
        recent.drain(0..recent.len() - 64);
    }
    map.insert("recent_closed_ids".to_owned(), Value::Array(recent));
    map.insert("closed_total".to_owned(), json!(total));
    let _ = claims.release(target, None);
    for a_s in &to_release {
        if let Ok(apid) = a_s.parse::<PersonId>()
            && apid != target
        {
            let _ = claims.release(apid, Some("arc"));
        }
    }
    for (aid, actors) in &closed {
        for a_s in actors {
            let Ok(apid) = a_s.parse::<PersonId>() else {
                continue;
            };
            if let Some(p) = db.people.get_mut(apid)
                && let Some(Value::Object(ag)) = p.agent.as_mut()
                && ag.get("arc_id").and_then(Value::as_str) == Some(aid.as_str())
            {
                ag.remove("arc_id");
            }
        }
    }
}
