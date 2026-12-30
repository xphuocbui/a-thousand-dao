//! Achievement evaluation and origin-unlock gating split from `lifecycle_codex.rs`
//! (`<= 780` LOC, `RC505-P1-35`, `RC505-P3-11`).

#[path = "lifecycle_one_life.rs"]
pub(crate) mod lifecycle_one_life;

use std::collections::BTreeSet;

use serde_json::Value;
use sim_combat::tribulation_rules::{is_tribulation_enabled, realm_slug_index};
use sim_core::{OrdMap, PersonId, PlaceId};
use sim_data::{AchievementDef, DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::super::extract_root_state;

/// Returns `true` when sandbox mode has been latched on `w_observer_state` (`RC16-5B-17`, `RC16-5C-06`).
#[must_use]
pub(crate) fn is_sandbox_latched(db: &WorldDb) -> bool {
    db.world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("sandbox_latched"))
        .and_then(Value::as_bool)
        == Some(true)
}

/// Resolves a realm slug or localized display name (e.g. `"truc_co"` or `"Trúc Cơ"`) to its realm index.
fn realm_slug_or_name_index(gd: &GameData, raw: &str) -> Option<i64> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    realm_slug_index(gd, trimmed).or_else(|| {
        gd.realms
            .iter()
            .position(|(_, k, r)| k == trimmed || r.id == trimmed || r.name == trimmed)
            .map(|idx| idx as i64)
    })
}

/// Pre-indexed Dao Do keystone node IDs and player event history so achievement evaluation
/// avoids `O(N_open * 8066)` scans and supports v1 event-history fallbacks (`RC5C-P2-04`).
pub(super) struct AchievementEvalCtx {
    keystone_ids: BTreeSet<u32>,
    player_event_tags: BTreeSet<String>,
    event_bt_ages: OrdMap<i64, f64>,
}

impl AchievementEvalCtx {
    pub(super) fn build(
        player: Option<&PersonRecord>,
        session: &SessionState,
        db: &WorldDb,
        gd: &GameData,
    ) -> Self {
        let mut keystone_ids = BTreeSet::new();
        for nd in &gd.dao_do_map.nodes {
            if nd.kind == "keystone" {
                keystone_ids.insert(nd.id);
            }
        }
        let mut player_event_tags = BTreeSet::new();
        let mut event_bt_ages: OrdMap<i64, f64> = OrdMap::new();
        if let Some(p) = player {
            let pid_str = p.id.as_str();
            let spy = gd
                .cultivation_realms_meta
                .sections
                .get("cultivation")
                .and_then(DataVal::as_map)
                .and_then(|m| m.get("seasons_per_year"))
                .and_then(DataVal::as_f64)
                .unwrap_or(4.0)
                .max(1.0);
            let spy_i = (spy.round() as i64).max(1);
            let cur_year = db
                .world
                .w_clock
                .as_ref()
                .and_then(|c| c.get("year"))
                .and_then(Value::as_i64)
                .unwrap_or(session.year);
            let cur_season = db
                .world
                .w_clock
                .as_ref()
                .and_then(|c| c.get("season_i"))
                .and_then(Value::as_i64)
                .or_else(|| {
                    db.world
                        .w_clock
                        .as_ref()
                        .and_then(|c| c.get("season"))
                        .and_then(Value::as_i64)
                        .map(|s| s.rem_euclid(spy_i))
                })
                .unwrap_or(session.season);
            for (_, ev) in db.events.iter() {
                let involves_player = ev.people.iter().any(|v| v.as_str() == Some(pid_str))
                    || ev
                        .data
                        .as_ref()
                        .and_then(|d| d.get("person_id").or_else(|| d.get("actor_id")))
                        .and_then(Value::as_str)
                        == Some(pid_str);
                if !involves_player {
                    continue;
                }
                if let Some(et) = ev.event_type.as_deref().filter(|s| !s.is_empty()) {
                    player_event_tags.insert(et.to_owned());
                }
                if let Some(ek) = ev.kind.as_deref().filter(|s| !s.is_empty()) {
                    player_event_tags.insert(ek.to_owned());
                }
                if let Some(data) = ev.data.as_ref() {
                    for k in ["milestone", "event", "template_id"] {
                        if let Some(tag) = data
                            .get(k)
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                        {
                            player_event_tags.insert(tag.to_owned());
                        }
                    }
                    let is_bt = matches!(
                        ev.event_type.as_deref().or(ev.kind.as_deref()),
                        Some("breakthrough" | "realm_breakthrough" | "player_breakthrough")
                    );
                    if is_bt {
                        let r_idx = data
                            .get("to_realm")
                            .or_else(|| data.get("realm_index"))
                            .and_then(Value::as_i64)
                            .or_else(|| {
                                // v1 `player_breakthrough` stores slug or display name in `data.refs.realm`.
                                data.get("realm")
                                    .or_else(|| data.get("refs").and_then(|r| r.get("realm")))
                                    .and_then(Value::as_str)
                                    .and_then(|raw| realm_slug_or_name_index(gd, raw))
                            });
                        // RC16-5C-06: compute exact breakthrough age without requiring `born_year`
                        // (`achievements.gd:251-254`).
                        let ev_age = data.get("age").and_then(Value::as_f64).or_else(|| {
                            if cur_year == 0 && cur_season == 0 && p.born_year.is_some() {
                                p.born_year
                                    .map(|by| (ev.year - by).max(0) as f64 + ev.season as f64 / spy)
                            } else if ev.year > cur_year
                                || (ev.year == cur_year && ev.season > cur_season)
                            {
                                Some(f64::INFINITY)
                            } else {
                                let elapsed = (cur_year - ev.year) as f64
                                    + (cur_season - ev.season) as f64 / spy;
                                Some((p.age - elapsed).max(0.0))
                            }
                        });
                        if let (Some(ri), Some(age)) = (r_idx, ev_age) {
                            let prev = event_bt_ages.get(&ri).copied();
                            if prev.is_none_or(|cur| age < cur) {
                                event_bt_ages.insert(ri, age);
                            }
                        }
                    }
                }
            }
        }
        Self {
            keystone_ids,
            player_event_tags,
            event_bt_ages,
        }
    }
}

/// Evaluates unlocked achievement ID slugs for origin gating (`views/lifecycle.rs`, `RC505-P1-35`).
pub(super) fn unlocked_achievement_ids(
    player: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
) -> OrdMap<String, ()> {
    let ctx = AchievementEvalCtx::build(player, session, db, gd);
    let mut ids = OrdMap::new();
    for (_, _, a) in gd.meta_achievements.achievements.iter() {
        if achievement_unlocked_with_ctx(a, player, session, db, gd, &ctx) {
            ids.insert(a.id.clone(), ());
        }
    }
    if let Some(p) = player {
        for persisted in persisted_achievement_ids(p, session) {
            ids.insert(persisted, ());
        }
    }
    ids
}

/// Collects previously persisted achievement IDs from `player.extras` and `session.knowledge`.
pub(super) fn persisted_achievement_ids(
    player: &PersonRecord,
    session: &SessionState,
) -> Vec<String> {
    let mut out = Vec::new();
    for src in [
        player.extras.get("achievements_unlocked"),
        session.knowledge.get("achievements_unlocked"),
    ]
    .into_iter()
    .flatten()
    {
        if let Some(arr) = src.as_array() {
            for v in arr {
                if let Some(id) = v.as_str().map(str::trim).filter(|s| !s.is_empty())
                    && !out.iter().any(|x| x == id)
                {
                    out.push(id.to_owned());
                }
            }
        } else if let Some(obj) = src.as_object() {
            for (k, v) in obj {
                if v != &Value::Bool(false) && !k.trim().is_empty() && !out.iter().any(|x| x == k) {
                    out.push(k.clone());
                }
            }
        }
    }
    out
}

/// Canonical single-source achievement evaluator & recorder (`IC-W16-M3-INT-04`).
/// Invoked by both the seasonal ticker (`5B`) and views (`5C`) so zero split-brain exists.
pub fn evaluate_and_record_achievements(
    db: &mut WorldDb,
    gd: &GameData,
    session: &SessionState,
    pid: PersonId,
) {
    if gd.meta_achievements.achievements.is_empty()
        || session.cheated
        || is_sandbox_latched(db)
        || matches!(session.playthrough_mode.as_str(), "observer" | "sandbox")
        || session.playthrough_status == "observer"
    {
        return;
    }
    let Some(person) = db.people.get(pid) else {
        return;
    };
    if person.birth_mode.as_deref() != Some("thien_dinh") {
        return;
    }
    let ctx = AchievementEvalCtx::build(Some(person), session, db, gd);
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
        if achievement_unlocked_with_ctx(ach, Some(person), session, db, gd, &ctx) {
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
    // T-029: persist newly unlocked early One-Life Codex/Karma milestones on the player.
    if let Some(p_snap) = db.people.get(pid) {
        let (_, newly_ol) =
            lifecycle_one_life::compute_new_one_life_milestone_karma(db, Some(gd), session, p_snap);
        if !newly_ol.is_empty()
            && let Some(p) = db.people.get_mut(pid)
        {
            let mut cur: Vec<String> = p
                .extras
                .get(lifecycle_one_life::ONE_LIFE_MILESTONES_KEY)
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            for mid in newly_ol {
                if !cur.contains(&mid) {
                    cur.push(mid);
                }
            }
            p.extras.insert(
                lifecycle_one_life::ONE_LIFE_MILESTONES_KEY.to_owned(),
                Value::Array(cur.into_iter().map(Value::String).collect()),
            );
        }
    }
}

/// Shared origin unlock check comparing achievement ID slugs against `unlocked_ids` (`RC505-P1-35`).
pub(super) fn origin_is_unlocked(
    o: &DataVal,
    unlocked_ids: &OrdMap<String, ()>,
    session: &SessionState,
) -> bool {
    if let Some(min_lives) = o.get("min_past_lives").and_then(DataVal::as_i64)
        && (session.past_ties.len() as i64) < min_lives
    {
        return false;
    }
    if let Some(req_ach) = o
        .get("unlock_achievement")
        .or_else(|| o.get("unlocked_by"))
        .or_else(|| o.get("unlock_requires"))
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
    {
        return unlocked_ids.contains_key(req_ach);
    }
    o.get("locked_by_default").and_then(DataVal::as_bool) != Some(true)
}

/// Evaluates whether `ach` is currently unlocked for `player` using a pre-built [`AchievementEvalCtx`].
pub(super) fn achievement_unlocked_with_ctx(
    ach: &AchievementDef,
    player: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
    ctx: &AchievementEvalCtx,
) -> bool {
    let Some(p) = player else { return false };
    // Rule 2 eligibility gates matching `achievements.gd:40-108` + `sandbox_latched` (`RC16-5B-17`).
    if session.cheated
        || is_sandbox_latched(db)
        || matches!(session.playthrough_mode.as_str(), "observer" | "sandbox")
        || session.playthrough_status == "observer"
        || p.birth_mode.as_deref() != Some("thien_dinh")
    {
        return false;
    }
    if ach.one_life
        && (session.playthrough_mode != "one_life"
            || session.death_reloaded
            || session.playthrough_id.is_empty())
    {
        return false;
    }
    if ach.requires_tribulation && !(session.tribulation_enabled && is_tribulation_enabled(gd)) {
        return false;
    }

    let has_persisted_mile = |mid: &str| -> bool {
        p.player_milestones
            .as_ref()
            .and_then(|v| v.get(mid))
            .and_then(Value::as_bool)
            .unwrap_or(false)
    };
    // RC15-5C-19: legacy event-tag fallback never applies to heir lives (`achievements.gd:165-171`).
    let has_mile = |mid: &str| -> bool {
        has_persisted_mile(mid) || (!session.is_heir_life && ctx.player_event_tags.contains(mid))
    };
    let h_realm = |target: i64, slug: &str| -> bool {
        if p.realm_index < target {
            return false;
        }
        if !session.is_heir_life {
            return true;
        }
        if target > session.start_realm_this_life {
            return true;
        }
        p.breakthrough_ages.as_ref().is_some_and(|ba| {
            ba.get(target.to_string().as_str())
                .or_else(|| (!slug.is_empty()).then(|| ba.get(slug)).flatten())
                .is_some()
        })
    };
    let h_up = |key: &str, val: f64, req: f64| -> bool {
        if val < req {
            return false;
        }
        if !session.is_heir_life {
            return true;
        }
        let base = session
            .heir_baselines
            .get(key)
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if base < req {
            return true;
        }
        has_persisted_mile(key)
    };
    let h_rank = |key: &str, rank: i64, max_rank: i64| -> bool {
        if rank < 1 || rank > max_rank {
            return false;
        }
        if !session.is_heir_life {
            return true;
        }
        let base_rank = session
            .heir_baselines
            .get(key)
            .and_then(Value::as_i64)
            .unwrap_or(0);
        if base_rank == 0 || base_rank > max_rank {
            return true;
        }
        has_persisted_mile(key)
    };

    let cond = &ach.condition;
    match cond.get("type").and_then(DataVal::as_str) {
        Some("realm") => {
            let slug = cond.get("realm").and_then(DataVal::as_str).unwrap_or("");
            let Some(need) = realm_slug_index(gd, slug) else {
                return false;
            };
            if !h_realm(need, slug) {
                return false;
            }
            if let Some(mx) = cond.get("max_age").and_then(DataVal::as_f64) {
                // Check `breakthrough_ages`, then event-history fallback, then heir-safe fallback (`RC5C-P2-04`).
                let bt_age = p
                    .breakthrough_ages
                    .as_ref()
                    .and_then(|v| v.get(need.to_string().as_str()).or_else(|| v.get(slug)))
                    .and_then(Value::as_f64)
                    .or_else(|| ctx.event_bt_ages.get(&need).copied())
                    .unwrap_or(if session.is_heir_life {
                        f64::INFINITY
                    } else {
                        p.age
                    });
                if bt_age > mx {
                    return false;
                }
            }
            if let Some(min_el) = cond.get("min_elements").and_then(DataVal::as_i64)
                && (extract_root_state(p)
                    .elements
                    .values()
                    .filter(|&&v| v > 0.0)
                    .count() as i64)
                    < min_el
            {
                return false;
            }
            if cond.get("sectless_life").and_then(DataVal::as_bool) == Some(true)
                && (p.sect_id.as_deref().is_some_and(|s| !s.is_empty())
                    || p.ever_joined_sect.unwrap_or(false))
            {
                return false;
            }
            if let Some(orig) = cond.get("origin").and_then(DataVal::as_str)
                && p.origin.as_deref() != Some(orig)
            {
                return false;
            }
            true
        }
        Some("age") => cond
            .get("age")
            .and_then(DataVal::as_f64)
            .is_some_and(|need| h_up("age", p.age, need)),
        Some("skill") => {
            let sk = cond.get("skill").and_then(DataVal::as_str).unwrap_or("");
            let lv = cond.get("level").and_then(DataVal::as_i64).unwrap_or(99) as f64;
            let have = p
                .skills
                .as_ref()
                .and_then(|m| m.get(sk))
                .map_or(0.0, |e| e.level as f64);
            !sk.is_empty() && h_up(&format!("skill:{sk}"), have, lv)
        }
        Some("formation") => {
            let need = cond.get("level").and_then(DataVal::as_i64).unwrap_or(99) as f64;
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
                let lv = d
                    .get("level")
                    .and_then(Value::as_i64)
                    .or_else(|| d.as_str().map(|_| 1));
                if let Some(lv) = lv {
                    lv_max = lv_max.max(lv);
                }
            }
            h_up("max_formation_level", lv_max as f64, need)
        }
        Some("abode_grade") => {
            let need = cond.get("grade").and_then(DataVal::as_i64).unwrap_or(99) as f64;
            let place_owned_grade = p
                .home_id
                .as_deref()
                .and_then(|hid| parse_prefixed_id::<PlaceId>("l", hid))
                .and_then(|lid| db.places.get(lid))
                .and_then(|pl| pl.qi.as_ref())
                .and_then(|q| q.get("abode"))
                .and_then(Value::as_object)
                .filter(|ab| ab.get("owner").and_then(Value::as_str) == Some(p.id.as_str()))
                .and_then(|ab| ab.get("grade"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let best_grade = p.abode_grade.unwrap_or(0).max(place_owned_grade);
            h_up("abode_grade", best_grade as f64, need)
        }
        Some("dao_do") => {
            let mut unique_nodes: BTreeSet<u32> = BTreeSet::new();
            for &nid in &p.tree_nodes {
                unique_nodes.insert(nid);
            }
            let mut has_clause = false;
            if let Some(need_nodes) = cond.get("nodes").and_then(DataVal::as_i64) {
                has_clause = true;
                if !h_up("dao_do_nodes", unique_nodes.len() as f64, need_nodes as f64) {
                    return false;
                }
            }
            if let Some(need_ks) = cond.get("keystones").and_then(DataVal::as_i64) {
                has_clause = true;
                let ks_open = unique_nodes
                    .iter()
                    .filter(|nid| ctx.keystone_ids.contains(nid))
                    .count() as f64;
                if !h_up("dao_do_keystones", ks_open, need_ks as f64) {
                    return false;
                }
            }
            has_clause
        }
        Some("beasts") => {
            let need = cond.get("count").and_then(DataVal::as_i64).unwrap_or(1) as f64;
            let owned = db
                .living()
                .iter()
                .filter(|&&id| {
                    db.people
                        .get(id)
                        .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p.id.as_str()))
                })
                .count() as i64;
            h_up("beasts", owned as f64, need)
        }
        Some("insect_colonies") => {
            let need = cond.get("count").and_then(DataVal::as_i64).unwrap_or(1) as f64;
            let cnt = p
                .insect_colonies
                .as_ref()
                .and_then(Value::as_array)
                .map_or(0, Vec::len) as f64;
            h_up("insect_colonies", cnt, need)
        }
        Some("bien_di") => {
            let need = cond.get("count").and_then(DataVal::as_i64).unwrap_or(1) as f64;
            h_up(
                "variants",
                extract_root_state(p).variants.len() as f64,
                need,
            )
        }
        Some("ranking") => {
            if cond.get("list").and_then(DataVal::as_str) != Some("van_dinh") {
                return false;
            }
            let max_rank = cond.get("max_rank").and_then(DataVal::as_i64).unwrap_or(0);
            let max_r = gd.realms.len().saturating_sub(1) as i64;
            let top_realms: Vec<i64> = gd
                .combat_rankings
                .config
                .get("top_realms")
                .and_then(DataVal::as_list)
                .map(|l| l.iter().filter_map(DataVal::as_i64).collect())
                .filter(|v: &Vec<i64>| !v.is_empty())
                .unwrap_or_else(|| vec![max_r]);
            if !p.alive || p.is_beast || !top_realms.contains(&p.realm_index) {
                return false;
            }
            let Some(me_rec) = db.ratings.get(&p.id) else {
                return false;
            };
            if me_rec.state.as_deref() != Some("rated") {
                return false;
            }
            let Some(my_rating) = me_rec.base.map(|b| b + me_rec.offset.unwrap_or(0.0)) else {
                return false;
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
            h_rank("van_dinh_rank", rank, max_rank)
        }
        Some("continue_generation") => {
            let need = cond.get("min_gen").and_then(DataVal::as_i64).unwrap_or(99);
            session.playthrough_mode == "continue" && session.fated_continue_generation >= need
        }
        Some("root_tier_mastery") => {
            let slug = cond.get("realm").and_then(DataVal::as_str).unwrap_or("");
            if !slug.is_empty() && realm_slug_index(gd, slug).is_none() {
                return false;
            }
            let Some(req_tiers) = cond.get("tiers").and_then(DataVal::as_list) else {
                return false;
            };
            if req_tiers.is_empty() {
                return false;
            }
            let recorded = session
                .knowledge
                .get("hoa_than_root_tiers")
                .or_else(|| p.extras.get("hoa_than_root_tiers"))
                .and_then(Value::as_array);
            let single_tier = p
                .hoa_than_root_tier
                .or_else(|| p.extras.get("hoa_than_root_tier").and_then(Value::as_i64));
            let mut have_tiers: Vec<i64> = recorded
                .map(|arr| arr.iter().filter_map(Value::as_i64).collect())
                .unwrap_or_default();
            if let Some(t) = single_tier
                && (1..=5).contains(&t)
                && !have_tiers.contains(&t)
            {
                have_tiers.push(t);
            }
            req_tiers
                .iter()
                .all(|req| req.as_i64().is_some_and(|t| have_tiers.contains(&t)))
        }
        Some("milestone" | "event") => {
            let ms = cond
                .get("milestone")
                .or_else(|| cond.get("event"))
                .and_then(DataVal::as_str)
                .unwrap_or("");
            !ms.is_empty() && has_mile(ms)
        }
        _ => false,
    }
}
