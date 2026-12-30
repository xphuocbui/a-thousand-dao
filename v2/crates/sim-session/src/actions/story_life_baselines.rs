//! Pre-life Continue-heir achievement baseline capture split from `story_life.rs`.

use serde_json::{Value, json};

const CANONICAL_HEIR_SKILLS: [&str; 6] = [
    "dan_dao",
    "luyen_khi",
    "phu_luc",
    "tran_phap",
    "linh_thuc",
    "ngu_thu",
];

/// Captures the flat pre-life Continue-heir achievement baseline snapshot matching
/// v1 `game_session.gd:13765-13811` and `views/lifecycle_achievements.rs`.
pub(super) fn capture_heir_achievement_baselines(
    db: &sim_state::WorldDb,
    gd: Option<&sim_data::GameData>,
    heir_pid: sim_core::PersonId,
    inherited_abode_grade: i64,
) -> Vec<(String, Value)> {
    let Some(p) = db.people.get(heir_pid) else {
        return Vec::new();
    };
    let mut out = Vec::with_capacity(16);
    for sk in CANONICAL_HEIR_SKILLS {
        let lv = p
            .skills
            .as_ref()
            .and_then(|m| m.get(sk))
            .map_or(0_i64, |e| e.level);
        out.push((format!("skill:{sk}"), json!(lv)));
    }
    if let Some(skills) = p.skills.as_ref() {
        for (sk, entry) in skills.iter() {
            if !CANONICAL_HEIR_SKILLS.contains(&sk.as_str()) {
                out.push((format!("skill:{sk}"), json!(entry.level)));
            }
        }
    }

    let mut lv_max = 0_i64;
    if let Some(obj) = p.formations.as_ref().and_then(Value::as_object) {
        for v in obj.values() {
            let lv = v
                .as_i64()
                .or_else(|| v.get("level").and_then(Value::as_i64))
                .unwrap_or(0);
            lv_max = lv_max.max(lv);
        }
    }
    for d in &p.known_diagrams {
        if let Some(lv) = d.get("level").and_then(Value::as_i64) {
            lv_max = lv_max.max(lv);
        }
    }
    out.push(("max_formation_level".to_owned(), json!(lv_max)));

    let owned_beasts = db
        .living()
        .iter()
        .filter(|&&id| {
            db.people
                .get(id)
                .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p.id.as_str()))
        })
        .count();
    out.push(("beasts".to_owned(), json!(owned_beasts)));

    let colonies = p
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    out.push(("insect_colonies".to_owned(), json!(colonies)));

    let variants = crate::views::extract_root_state(p).variants.len();
    out.push(("variants".to_owned(), json!(variants)));
    out.push(("age".to_owned(), json!(p.age.max(0.0))));

    let unique_nodes: std::collections::BTreeSet<u32> = p.tree_nodes.iter().copied().collect();
    out.push(("dao_do_nodes".to_owned(), json!(unique_nodes.len())));

    let ks_count = gd.map_or(0_usize, |d| {
        let ks_ids: std::collections::BTreeSet<u32> = d
            .dao_do_map
            .nodes
            .iter()
            .filter(|nd| nd.kind == "keystone")
            .map(|nd| nd.id)
            .collect();
        unique_nodes
            .iter()
            .filter(|nid| ks_ids.contains(nid))
            .count()
    });
    out.push(("dao_do_keystones".to_owned(), json!(ks_count)));

    let place_owned_grade = p
        .home_id
        .as_deref()
        .and_then(|hid| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", hid))
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(Value::as_object)
        .filter(|ab| ab.get("owner").and_then(Value::as_str) == Some(p.id.as_str()))
        .and_then(|ab| ab.get("grade"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let abode_grade = p
        .abode_grade
        .unwrap_or(0)
        .max(place_owned_grade)
        .max(inherited_abode_grade);
    out.push(("abode_grade".to_owned(), json!(abode_grade)));

    let vd_rank = gd.map_or(0_i64, |d| compute_heir_van_dinh_rank(db, d, p));
    out.push(("van_dinh_rank".to_owned(), json!(vd_rank)));
    out
}

fn compute_heir_van_dinh_rank(
    db: &sim_state::WorldDb,
    gd: &sim_data::GameData,
    p: &sim_data::PersonRecord,
) -> i64 {
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let top_realms: Vec<i64> = gd
        .combat_rankings
        .config
        .get("top_realms")
        .and_then(sim_data::DataVal::as_list)
        .map(|l| l.iter().filter_map(sim_data::DataVal::as_i64).collect())
        .filter(|v: &Vec<i64>| !v.is_empty())
        .unwrap_or_else(|| vec![max_r]);
    if !p.alive || p.is_beast || !top_realms.contains(&p.realm_index) {
        return 0;
    }
    let Some(me_rec) = db.ratings.get(&p.id) else {
        return 0;
    };
    if me_rec.state.as_deref() != Some("rated") {
        return 0;
    }
    let Some(my_rating) = me_rec.base.map(|b| b + me_rec.offset.unwrap_or(0.0)) else {
        return 0;
    };
    let my_n = me_rec.n.unwrap_or(0);
    let my_age = p.age;
    let my_num = p.parsed_id();
    let mut rank = 1_i64;
    for &id in db.living() {
        let Some(o) = db.people.get(id) else {
            continue;
        };
        if !o.alive || o.is_beast || o.is_player || o.id == p.id {
            continue;
        }
        if !top_realms.contains(&o.realm_index) {
            continue;
        }
        let Some(orec) = db.ratings.get(&o.id) else {
            continue;
        };
        if orec.state.as_deref() != Some("rated") {
            continue;
        }
        let Some(other_rating) = orec.base.map(|b| b + orec.offset.unwrap_or(0.0)) else {
            continue;
        };
        let other_n = orec.n.unwrap_or(0);
        let beats_me = if (other_rating - my_rating).abs() > f64::EPSILON {
            other_rating > my_rating
        } else if other_n != my_n {
            other_n > my_n
        } else if (o.age - my_age).abs() > f64::EPSILON {
            o.age > my_age
        } else if let Some(mn) = my_num {
            id.cmp_numeric(mn) == std::cmp::Ordering::Less
        } else {
            o.id < p.id
        };
        if beats_me {
            rank += 1;
        }
    }
    rank
}

/// Clears non-divine heir baseline keys between lives so Rebirth and subsequent heirs never
/// inherit stale ancestor thresholds (`T-022`).
pub(super) fn clear_stale_session_heir_baselines(session: &mut sim_state::SessionState) {
    let stale_keys: Vec<String> = session
        .heir_baselines
        .keys()
        .filter(|k| !k.starts_with("__divine_"))
        .cloned()
        .collect();
    for k in stale_keys {
        session.heir_baselines.shift_remove(&k);
    }
}

/// Propagates `old_pid`'s Great Project patronage to `heir_pid` while stamping
/// `lineage_patron_ids[heir_pid] = old_pid` so heirs keep patron access without re-farming
/// `great_project_patronage` fresh Karma (`session_succession.gd:2476`, `T-022`).
pub(super) fn inherit_lineage_great_project_patronage(
    db: &mut sim_state::WorldDb,
    old_pid: sim_core::PersonId,
    heir_pid: sim_core::PersonId,
) {
    let old_s = old_pid.to_string();
    let heir_s = heir_pid.to_string();
    for (_, gp) in db.great_projects.iter_mut() {
        let is_old_patron = gp
            .patron_ids
            .as_ref()
            .or_else(|| gp.extras.get("patron_ids"))
            .and_then(Value::as_object)
            .and_then(|m| m.get(&old_s))
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if !is_old_patron {
            continue;
        }
        let mut patrons = gp
            .patron_ids
            .as_ref()
            .or_else(|| gp.extras.get("patron_ids"))
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        if !patrons
            .get(&heir_s)
            .and_then(Value::as_bool)
            .unwrap_or(false)
        {
            patrons.insert(heir_s.clone(), Value::Bool(true));
            gp.patron_ids = Some(Value::Object(patrons));
            let mut lin = gp
                .extras
                .get("lineage_patron_ids")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            lin.insert(heir_s.clone(), Value::String(old_s.clone()));
            gp.extras
                .insert("lineage_patron_ids".to_owned(), Value::Object(lin));
        }
    }
}

/// Materializes an NPC heir's lazy Natal Treasure tenure `(natal_base_seasons, natal_anchor_season)`
/// into active player `natal_seasons` before player control begins (`codex-karmic-carryover.md` Rule 4c).
pub(crate) fn materialize_heir_natal_tenure(
    db: &mut sim_state::WorldDb,
    heir_pid: sim_core::PersonId,
    abs_season: i64,
) {
    let Some(heir) = db.people.get_mut(heir_pid) else {
        return;
    };
    let has_natal = heir
        .natal_item_id
        .as_deref()
        .is_some_and(|s| !s.trim().is_empty());
    if !has_natal {
        heir.natal_seasons = None;
        heir.natal_base_seasons = None;
        heir.natal_anchor_season = None;
        heir.natal_paused = None;
        return;
    }
    let paused = heir.natal_paused.unwrap_or(false)
        || heir.extras.get("natal_paused").and_then(Value::as_bool) == Some(true);
    let base = heir.natal_base_seasons.unwrap_or(0).max(0) as f64;
    let anchor = heir.natal_anchor_season.unwrap_or(-1);
    let eff = if paused {
        heir.natal_seasons.unwrap_or(base).max(base)
    } else if anchor >= 0 {
        let step = if sim_world::build_gen::person_has_capability(heir, 3) {
            2.0
        } else {
            1.0
        };
        let elapsed = (abs_season - anchor).max(0) as f64;
        (base + elapsed * step).max(heir.natal_seasons.unwrap_or(0.0))
    } else {
        heir.natal_seasons.unwrap_or(base).max(base)
    };
    heir.natal_seasons = Some(eff);
    heir.natal_base_seasons = None;
    heir.natal_anchor_season = None;
}

/// Preserves fixed-world common geography & Codex knowledge across Continue-mode succession
/// while scrubbing per-life ephemeral clues, traversal trails, and local hidden reveals (`T-022`).
pub(super) fn reset_knowledge_for_succession(
    db: &mut sim_state::WorldDb,
    session: &mut sim_state::SessionState,
    gd: Option<&sim_data::GameData>,
    old_pid: sim_core::PersonId,
    next_pid: sim_core::PersonId,
    can_write_codex: bool,
) {
    if can_write_codex {
        // Carry predecessor's earned achievements onto session Codex before switching players.
        if let Some(arr) = db
            .people
            .get(old_pid)
            .and_then(|p| p.extras.get("achievements_unlocked"))
            .and_then(Value::as_array)
        {
            let mut merged: Vec<String> = session
                .knowledge
                .get("achievements_unlocked")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            for id in arr.iter().filter_map(Value::as_str) {
                if !id.is_empty() && !merged.iter().any(|x| x == id) {
                    merged.push(id.to_owned());
                }
            }
            if !merged.is_empty() {
                session.knowledge.insert(
                    "achievements_unlocked".to_owned(),
                    Value::Array(merged.into_iter().map(Value::String).collect()),
                );
            }
        }
        // Promote discovered secret IDs from per-life `found` into persistent Codex `known`.
        let found_secret_keys: Vec<String> = match session.knowledge.get("found") {
            Some(Value::Object(m)) => m
                .iter()
                .filter(|(k, v)| *v != &Value::Bool(false) && !is_local_place_key(k))
                .map(|(k, _)| k.clone())
                .collect(),
            Some(Value::Array(a)) => a
                .iter()
                .filter_map(Value::as_str)
                .filter(|k| !is_local_place_key(k))
                .map(str::to_owned)
                .collect(),
            _ => Vec::new(),
        };
        if !found_secret_keys.is_empty() {
            let mut known_map = match session.knowledge.get("known") {
                Some(Value::Object(m)) => m.clone(),
                Some(Value::Array(arr)) => {
                    let mut m = serde_json::Map::new();
                    for v in arr {
                        if let Some(s) = v.as_str().map(str::trim).filter(|s| !s.is_empty()) {
                            m.insert(s.to_owned(), Value::Bool(true));
                        }
                    }
                    m
                }
                _ => serde_json::Map::new(),
            };
            for sk in found_secret_keys {
                let key = if sk.contains(':') {
                    sk
                } else {
                    format!("secret:{sk}")
                };
                known_map.insert(key, Value::Bool(true));
            }
            session
                .knowledge
                .insert("known".to_owned(), Value::Object(known_map));
        }
    }

    strip_local_place_knowledge_keys(session);

    // Clear per-life ephemeral discovery/local reveal keys only, then immediately re-seed
    // fixed-world common geography (`overview_kinds`, `famous`, home region, loc & signposts).
    for k in ["places", "found", "crossed", "clues"] {
        session.knowledge.shift_remove(&k.to_owned());
    }
    crate::ticker::helpers_state::seed_initial_map_knowledge(db, session, gd, next_pid);
    if let Some(loc) = db
        .people
        .get(next_pid)
        .and_then(|p| p.location_id.clone())
        .filter(|s| !s.is_empty())
    {
        crate::ticker::helpers_state::mark_person_visited_and_known_with_gd(
            db, session, gd, next_pid, &loc,
        );
    }
}

/// Strips bare local place keys (`l<digits>` / `place:l<digits>`) from `session.knowledge["known"]`
/// and `["seen"]` while preserving all Codex book entries (`recipe:*`, `herb:*`, `variant:*`,
/// `secret:*`, `cast:*`, `history:*`, etc.).
pub(crate) fn strip_local_place_knowledge_keys(session: &mut sim_state::SessionState) {
    for bucket in ["known", "seen"] {
        match session.knowledge.get_mut(bucket) {
            Some(Value::Object(m)) => {
                m.retain(|k, _| !is_local_place_key(k));
            }
            Some(Value::Array(a)) => {
                a.retain(|v| v.as_str().is_none_or(|s| !is_local_place_key(s)));
            }
            _ => {}
        }
    }
}

fn is_local_place_key(key: &str) -> bool {
    let trimmed = key.strip_prefix("place:").unwrap_or(key);
    trimmed
        .strip_prefix('l')
        .is_some_and(|rest| !rest.is_empty() && rest.bytes().all(|b| b.is_ascii_digit()))
}
