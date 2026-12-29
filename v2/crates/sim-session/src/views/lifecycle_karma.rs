//! Canonical Gen 2+ fresh-achievement Karma evaluator shared by death Karma crediting
//! (`ticker/helpers_player.rs`) and `SuccessionDetailView` (`views/lifecycle.rs`).

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

/// Evaluated Gen 2+ fresh-achievement Karma bonus & itemized breakdown (`meta_codex.json`, `T-022`).
#[derive(Debug, Default, Clone)]
pub(crate) struct FreshKarmaAward {
    pub(crate) total: i64,
    pub(crate) breakdown: BTreeMap<String, i32>,
    pub(crate) newly_credited: Vec<String>,
}

/// Evaluates canonical Gen 2+ fresh-achievement Karma (plus `dao_stele_karma_boon`) matching
/// `assets/data/meta_codex.json` (`fresh_achievement_karma`) and v1 `karmic_rules.gd:79-177`.
/// Shared by both death Karma crediting (`helpers_player.rs`) and `SuccessionDetailView`.
#[must_use]
pub(crate) fn compute_fresh_karma_award(
    db: &WorldDb,
    gd: Option<&GameData>,
    session: &SessionState,
    person: &PersonRecord,
    ascended: bool,
) -> FreshKarmaAward {
    let mut out = FreshKarmaAward::default();
    let mode_ok = matches!(session.playthrough_mode.as_str(), "continue" | "mortal");
    let birth_ok = person.birth_mode.as_deref().unwrap_or("thien_dinh") == "thien_dinh";
    let tainted = session.cheated
        || crate::ticker::helpers_state::is_sandbox_authorized(session, db)
        || session.playthrough_mode == "observer";
    if !mode_ok || !birth_ok || tainted {
        return out;
    }

    let fa_cfg = gd.and_then(|d| d.meta_codex.config.get("fresh_achievement_karma"));
    let min_gen = fa_cfg
        .and_then(|c| c.get("min_generation"))
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .max(2);
    let cap_per_life = fa_cfg
        .and_then(|c| c.get("cap_per_life"))
        .and_then(DataVal::as_i64)
        .unwrap_or(6);
    let climb_max = fa_cfg
        .and_then(|c| c.get("na_ht_stage_climb_max"))
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .max(1);
    let ms_weight = |k: &str, fb: i64| -> i64 {
        fa_cfg
            .and_then(|c| c.get("milestones")?.get(k))
            .and_then(DataVal::as_i64)
            .unwrap_or(fb)
            .max(0)
    };

    let mut credited = BTreeSet::new();
    for src in [
        session.knowledge.get("fresh_karma_credited"),
        db.world
            .extras
            .get("w_succession_escrow")
            .and_then(|e| e.get("fresh_karma_credited")),
    ]
    .into_iter()
    .flatten()
    {
        if let Some(obj) = src.as_object() {
            for (k, v) in obj {
                if v != &Value::Bool(false) && !k.is_empty() {
                    credited.insert(k.clone());
                }
            }
        }
    }

    let pid_str = person.id.as_str();
    let has_mile = |k: &str| -> bool {
        person
            .player_milestones
            .as_ref()
            .and_then(|m| m.get(k))
            .and_then(Value::as_bool)
            .unwrap_or(false)
    };
    let mut remaining = if cap_per_life > 0 {
        cap_per_life
    } else {
        i64::MAX
    };
    let award_flat =
        |out: &mut FreshKarmaAward, rem: &mut i64, bucket: &str, raw_pts: i64, keys: &[String]| {
            if *rem <= 0 || raw_pts <= 0 || keys.is_empty() {
                return;
            }
            let pts = raw_pts.min(*rem);
            out.total += pts;
            *rem = rem.saturating_sub(pts);
            out.breakdown.insert(bucket.to_owned(), pts as i32);
            for ck in keys {
                if !ck.is_empty() && !out.newly_credited.contains(ck) {
                    out.newly_credited.push(ck.clone());
                }
            }
        };

    if session.continue_generation >= min_gen || session.is_heir_life {
        // 1. Fresh completed Great Project patronage (strict `is_gp_complete_active`, excluding
        //    inherited lineage patronage; `T022-P1-02`).
        let mut gp_keys: Vec<String> = db
            .great_projects
            .values()
            .filter(|gp| {
                let is_patron = gp
                    .patron_ids
                    .as_ref()
                    .or_else(|| gp.extras.get("patron_ids"))
                    .and_then(Value::as_object)
                    .and_then(|m| m.get(pid_str))
                    .and_then(Value::as_bool)
                    .unwrap_or(false);
                let inherited = gp
                    .extras
                    .get("lineage_patron_ids")
                    .and_then(Value::as_object)
                    .is_some_and(|m| m.contains_key(pid_str));
                let complete = sim_world::provinces::is_gp_complete_active(gp);
                is_patron && !inherited && complete && !gp.id.is_empty()
            })
            .map(|gp| format!("gp:{}", gp.id))
            .filter(|k| !credited.contains(k))
            .collect();
        if gp_keys.is_empty() && has_mile("great_project_completed") {
            let mk = format!("gp_milestone:{pid_str}");
            if !credited.contains(&mk) {
                gp_keys.push(mk);
            }
        }
        award_flat(
            &mut out,
            &mut remaining,
            "great_project_patronage",
            ms_weight("great_project_patronage", 2),
            &gp_keys,
        );

        // 2. Fresh Major & Legendary quest clears (live `status`/`kind`/`player_id` schema with
        //    legacy `state`/`tier`/`person_id`/`actor_id` fallbacks; `T022-P1-01`).
        let mut major_keys: Vec<String> = Vec::new();
        let mut leg_keys: Vec<String> = Vec::new();
        for (map_key, q) in db.quests.iter() {
            let actor = q
                .fields
                .get("player_id")
                .or_else(|| q.fields.get("person_id"))
                .or_else(|| q.fields.get("actor_id"))
                .and_then(Value::as_str);
            if actor != Some(pid_str) {
                continue;
            }
            let st = q
                .fields
                .get("status")
                .or_else(|| q.fields.get("state"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let qid = if q.id.is_empty() {
                map_key.as_str()
            } else {
                q.id.as_str()
            };
            if !matches!(st, "completed" | "orphaned_completed") || qid.is_empty() {
                continue;
            }
            match q
                .fields
                .get("kind")
                .or_else(|| q.fields.get("tier"))
                .and_then(Value::as_str)
            {
                Some("major") => {
                    let k = format!("quest_major:{qid}");
                    if !credited.contains(&k) {
                        major_keys.push(k);
                    }
                }
                Some("legendary") => {
                    let k = format!("quest_legendary:{qid}");
                    if !credited.contains(&k) {
                        leg_keys.push(k);
                    }
                }
                _ => {}
            }
        }
        if major_keys.is_empty() && has_mile("major_quest_completed") {
            let mk = format!("quest_major_milestone:{pid_str}");
            if !credited.contains(&mk) {
                major_keys.push(mk);
            }
        }
        if leg_keys.is_empty() && has_mile("legendary_quest_completed") {
            let mk = format!("quest_legendary_milestone:{pid_str}");
            if !credited.contains(&mk) {
                leg_keys.push(mk);
            }
        }
        award_flat(
            &mut out,
            &mut remaining,
            "major_quest_clear",
            ms_weight("major_quest_clear", 1),
            &major_keys,
        );
        award_flat(
            &mut out,
            &mut remaining,
            "legendary_quest_clear",
            ms_weight("legendary_quest_clear", 2),
            &leg_keys,
        );

        // 3. Fresh NA (realm 3) / HT (realm 4) small-stage climbs without double-paying heir start
        //    or burning unrewarded stage keys past `cap_per_life` (`T022-P1-03`).
        if remaining > 0 && person.realm_index >= 3 {
            let stg_now = person.stage.max(0);
            let start_realm = if session.start_realm_this_life > 0 {
                session.start_realm_this_life
            } else {
                session
                    .heir_baselines
                    .get("start_realm")
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
            };
            let start_stg = session
                .heir_baselines
                .get("start_stage")
                .and_then(Value::as_i64)
                .or_else(|| {
                    db.world
                        .extras
                        .get("w_succession_escrow")
                        .and_then(|e| e.get("start_stage_this_life"))
                        .and_then(Value::as_i64)
                })
                .unwrap_or(0)
                .max(0);
            let fresh_stages = if session.is_heir_life {
                if person.realm_index == start_realm {
                    (stg_now - start_stg).max(0)
                } else if person.realm_index > start_realm {
                    stg_now
                } else {
                    0
                }
            } else {
                stg_now
            };
            let per_stage = ms_weight("na_ht_stage_climb", 1);
            if fresh_stages > 0 && per_stage > 0 {
                let stg_keys: Vec<String> = (1..=fresh_stages)
                    .map(|delta| {
                        format!(
                            "stage:{pid_str}:{}:{}",
                            person.realm_index,
                            stg_now - fresh_stages + delta
                        )
                    })
                    .filter(|k| !credited.contains(k))
                    .take(climb_max as usize)
                    .collect();
                if !stg_keys.is_empty() {
                    let full_climbs = (remaining / per_stage).min(stg_keys.len() as i64);
                    let (award_pts, cred_count) = if full_climbs > 0 {
                        (full_climbs * per_stage, full_climbs as usize)
                    } else {
                        (remaining, 1)
                    };
                    out.total += award_pts;
                    remaining = remaining.saturating_sub(award_pts);
                    out.breakdown
                        .insert("na_ht_stage_climb".to_owned(), award_pts as i32);
                    for ck in &stg_keys[..cred_count] {
                        if !ck.is_empty() && !out.newly_credited.contains(ck) {
                            out.newly_credited.push(ck.clone());
                        }
                    }
                }
            }
        }

        // 4. Fresh Ascension clear.
        if ascended {
            let ak = format!("ascended:{pid_str}");
            if !credited.contains(&ak) {
                award_flat(
                    &mut out,
                    &mut remaining,
                    "ascension_clear",
                    ms_weight("ascension_clear", 2),
                    &[ak],
                );
            }
        }
    }

    // 5. Dao Stele Karma Boon (+1 once per life, including Gen 1, sharing `remaining` cap;
    //    `T022-P1-03`, `T022-NIT-01`).
    let stele_boons = person
        .player_milestones
        .as_ref()
        .and_then(|m| m.get("dao_stele_karma_boons"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(
            person
                .extras
                .get("dao_stele_karma_boons")
                .and_then(Value::as_i64)
                .unwrap_or(0),
        );
    let stele_key = format!("dao_stele_karma:{pid_str}");
    if stele_boons >= 1 && !credited.contains(&stele_key) {
        award_flat(
            &mut out,
            &mut remaining,
            "dao_stele_karma_boon",
            1,
            &[stele_key],
        );
    }
    out
}

/// Computes itemized fresh-achievement Karma breakdown for `SuccessionDetailView`, reading the
/// post-death credited snapshot from `session.last_death` when available so it matches
/// `credit_player_death_karma_checked` 1:1 (`T-022`, `RC-003`).
#[must_use]
pub(super) fn compute_fresh_karma_breakdown(
    person: Option<&PersonRecord>,
    _peak_realm_index: i32,
    ascended: bool,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> BTreeMap<String, i32> {
    if session.life_over
        && let Some(obj) = session
            .last_death
            .get("fresh_karma_breakdown")
            .and_then(Value::as_object)
        && !obj.is_empty()
    {
        return obj
            .iter()
            .filter_map(|(k, v)| {
                v.as_i64()
                    .filter(|&n| n != 0)
                    .map(|n| (k.clone(), n as i32))
            })
            .collect();
    }
    let Some(p) = person else {
        return BTreeMap::new();
    };
    compute_fresh_karma_award(db, gd, session, p, ascended).breakdown
}
