//! `GameData`-to-runtime converters and live `S9_traits` / `S10_news` hooks for `WorldTicker`.

use serde_json::{Value, json};
use sim_combat::compiler::constants_from_game_data;
use sim_combat::ranking::{PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::Profile;
use sim_core::{EventId, PersonId};
use sim_data::{DataVal, GameData};
use sim_state::WorldDb;
use sim_story::cast_life::{CastArrivalDef, CourtshipArcDef};
use sim_story::quests::QuestTemplate;
use sim_story::scripted::{ScriptedBranch, ScriptedEventDef};
use sim_world::NewsEntry;
use sim_world::rating_bg_compile::{PairJob, RatingBudgetConfig, SeasonBatchInput};

/// Converts loaded `gd.scripted_events` into `sim_story::scripted::ScriptedEventDef`.
pub(super) fn scripted_defs_from_gd(gd: &GameData) -> Vec<ScriptedEventDef> {
    gd.scripted_events
        .iter()
        .map(|(_, _, sd)| {
            let mut required_cast = sd.requires_alive.clone();
            if required_cast.is_empty() && !sd.cast_key.is_empty() {
                required_cast.push(sd.cast_key.clone());
            }
            let branches = if sd.branches.is_empty() {
                vec![ScriptedBranch {
                    branch_id: "default".to_owned(),
                    text: if !sd.legacy_title_en.is_empty() {
                        sd.legacy_title_en.clone()
                    } else {
                        sd.id.clone()
                    },
                    sect_id: (!sd.sect.is_empty()).then(|| sd.sect.clone()),
                    ..ScriptedBranch::default()
                }]
            } else {
                sd.branches
                    .iter()
                    .map(|b| ScriptedBranch {
                        branch_id: b.branch_id.clone(),
                        required_world_flag: b.requires_flags.first().cloned(),
                        forbidden_world_flag: b.forbidden_flags.first().cloned(),
                        text: if !b.headline_en.is_empty() {
                            b.headline_en.clone()
                        } else if !b.headline_vi.is_empty() {
                            b.headline_vi.clone()
                        } else {
                            sd.id.clone()
                        },
                        sect_id: (!sd.sect.is_empty()).then(|| sd.sect.clone()),
                        sect_treasury_delta: b
                            .mutations
                            .get(&"sect_treasury_delta".to_owned())
                            .and_then(DataVal::as_f64)
                            .unwrap_or(0.0),
                        sect_loyalty_delta: b
                            .mutations
                            .get(&"sect_loyalty_delta".to_owned())
                            .and_then(DataVal::as_f64)
                            .unwrap_or(0.0),
                        set_world_flags: b
                            .mutations
                            .get(&"set_world_flags".to_owned())
                            .and_then(DataVal::as_list)
                            .map(|l| {
                                l.iter()
                                    .filter_map(DataVal::as_str)
                                    .map(str::to_owned)
                                    .collect()
                            })
                            .unwrap_or_default(),
                        ..ScriptedBranch::default()
                    })
                    .collect()
            };
            ScriptedEventDef {
                id: sd.id.clone(),
                year: sd.year,
                season: sd.season,
                required_cast,
                branches,
            }
        })
        .collect()
}

/// Converts loaded `gd.cast_life_events` into `(arrivals, courtships)` for `S8_cast_life`.
pub(super) fn cast_life_from_gd(gd: &GameData) -> (Vec<CastArrivalDef>, Vec<CourtshipArcDef>) {
    let start_year = if gd.world_history.start_year > 0 {
        gd.world_history.start_year
    } else {
        1200
    };
    let arrivals = gd
        .cast_life_events
        .timed_arrivals
        .iter()
        .map(|a| {
            let realm_index = gd
                .realms
                .iter()
                .find(|(_, _, r)| r.id == a.realm)
                .map_or(0, |(i, _, _)| i.index() as i64);
            let trig_year = a
                .fields
                .get(&"trigger".to_owned())
                .and_then(|t| t.get("year"))
                .and_then(DataVal::as_i64)
                .map_or(start_year + 2, |y| y as i32);
            CastArrivalDef {
                cast_key: a.cast_key.clone(),
                name: if !a.name_en.is_empty() {
                    a.name_en.clone()
                } else {
                    a.name.clone()
                },
                year: trig_year,
                season: 0,
                realm_index,
                sect_id: (!a.sect.is_empty()).then(|| a.sect.clone()),
                location_id: a.home.as_i64().map(|id| format!("l{id}")),
            }
        })
        .collect();
    let courtships = gd
        .cast_life_events
        .courtship_arcs
        .iter()
        .map(|c| CourtshipArcDef {
            id: c.id.clone(),
            actor_a: c.actor_a.clone(),
            actor_b: c.actor_b.clone(),
            start_year: c
                .stages
                .first()
                .and_then(|s| s.min_year)
                .unwrap_or(start_year + 1),
            total_stages: c.stages.len().max(1) as u32,
        })
        .collect();
    (arrivals, courtships)
}

/// Converts loaded `gd.quest_templates` (225) into `sim_story::quests::QuestTemplate`.
pub(super) fn quest_templates_from_gd(gd: &GameData) -> Vec<QuestTemplate> {
    gd.quest_templates
        .iter()
        .map(|(_, _, q)| {
            let kind = q
                .stages
                .first()
                .map(|s| s.kind.clone())
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| "errand".to_owned());
            let base_lt = match q.tier.as_str() {
                "legendary" => 250.0,
                "major" => 90.0,
                "ordinary" => 35.0,
                _ => 15.0,
            };
            let deadline = q
                .stages
                .iter()
                .filter_map(|s| s.window.or(s.seasons))
                .sum::<i32>()
                .max(4);
            QuestTemplate {
                id: q.id.clone(),
                kind,
                title: q.name.clone(),
                realm_min: i64::from(q.realm_min),
                base_reward_stones: base_lt,
                base_reward_tu_vi: base_lt * 0.6,
                deadline_seasons: i64::from(deadline),
                total_stages: q.stages.len().max(1) as u32,
                ..QuestTemplate::default()
            }
        })
        .collect()
}

/// Builds a lightweight live `T-1` ratings batch from actual living `WorldDb` fighters.
pub(super) fn build_live_ratings_batch(
    db: &WorldDb,
    gd: &GameData,
    panel_ids: &[PersonId],
    seed: u64,
    abs_s: i64,
) -> Option<SeasonBatchInput> {
    if panel_ids.is_empty() {
        return None;
    }
    let k = constants_from_game_data(gd).ok()?;
    let sample_cap = panel_ids.len().min(2);
    let mut profiles = Vec::with_capacity(sample_cap);
    let mut panel_jobs = Vec::with_capacity(sample_cap);
    for &pid in panel_ids.iter().take(sample_cap) {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let r = p.realm_index.clamp(0, 4) as usize;
        let mult = f64::from((r + 1) as u32);
        let prof = Profile {
            realm: r,
            m: 4.0 * mult * p.vitality.clamp(0.2, 1.0),
            n_body: 1.5 * mult,
            n_qi: 1.5 * mult,
            ward_pts: 360.0 * mult,
            drain: 0.8,
            block: 16.0,
            stage_mult: 1.0 + 0.12 * (p.stage.clamp(0, 3) as f64),
            ..Profile::default()
        };
        panel_jobs.push(PanelJobIn {
            profile: prof.clone(),
            id: pid.to_string(),
            realm: r,
            warm: db.ratings.contains_key(&pid.to_string()),
            start_k: 0,
            coarse: true,
            counts: Vec::new(),
        });
        profiles.push(prof);
    }
    if profiles.is_empty() {
        return None;
    }
    let mut ladder_profs = Vec::with_capacity(5);
    let mut ladders = Vec::with_capacity(5);
    for r in 0..5usize {
        let mult = f64::from((r + 1) as u32);
        ladder_profs.push(Profile {
            realm: r,
            m: 4.0 * mult,
            n_body: 1.5 * mult,
            n_qi: 1.5 * mult,
            ward_pts: 400.0 * mult,
            drain: 0.8,
            block: 18.0,
            stage_mult: 1.0,
            ..Profile::default()
        });
        let anchor = gd
            .combat_rankings
            .anchors
            .get(r)
            .copied()
            .unwrap_or(1000.0 + (r as f64) * 20_000.0);
        ladders.push((-8..=8).map(|rk| anchor + f64::from(rk) * 120.0).collect());
    }
    let refs: Vec<&Profile> = ladder_profs.iter().collect();
    let ladder = build_ladder_data(&refs, ladders, -8, 8, 16).ok()?;
    let pair_jobs = if profiles.len() >= 2 {
        vec![PairJob {
            lo_id: panel_jobs[0].id.clone(),
            hi_id: panel_jobs[1].id.clone(),
            a_idx: 0,
            b_idx: 1,
            duel_idx: 0,
            as_a: true,
        }]
    } else {
        Vec::new()
    };
    Some(SeasonBatchInput {
        season: abs_s,
        game_seed: seed as i64,
        constants: k,
        ladder,
        profiles,
        pair_jobs,
        panel_jobs,
        knobs: PanelKnobs {
            warm_step: 4,
            cold_step: 8,
            probe_fights: 1,
            coarse_probe_fights: 1,
            coarse_bracket: 2,
            prior_games: 1.0,
        },
        budget: RatingBudgetConfig::default(),
        stress_mode: false,
    })
}

/// Real `S9_traits`: enforces opposed-trait exclusions & veteran milestone trait on cast/player.
pub(super) fn run_s9_traits(db: &mut WorldDb, gd: Option<&GameData>, year: i32) -> usize {
    let Some(data) = gd else { return 0 };
    if data.traits.is_empty() {
        return 0;
    }
    let opposed = &data.traits_meta.opposed_v2;
    let mut updated = 0usize;
    let sample: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.alive && (p.is_player || p.cast_key.is_some()))
        })
        .take(48)
        .collect();
    for pid in sample {
        let Some(p) = db.people.get_mut(pid) else {
            continue;
        };
        if !opposed.is_empty() && p.traits.len() >= 2 {
            let before = p.traits.len();
            let mut drop_ids = Vec::new();
            for pair in opposed {
                if pair.len() >= 2
                    && p.traits
                        .iter()
                        .any(|v| v.as_str() == Some(pair[0].as_str()))
                    && p.traits
                        .iter()
                        .any(|v| v.as_str() == Some(pair[1].as_str()))
                {
                    drop_ids.push(pair[1].clone());
                }
            }
            if !drop_ids.is_empty() {
                p.traits
                    .retain(|v| !v.as_str().is_some_and(|s| drop_ids.iter().any(|d| d == s)));
                if p.traits.len() != before {
                    updated += 1;
                }
            }
        }
        if p.aged_old
            && !p.traits.iter().any(|v| v.as_str() == Some("veteran"))
            && data.traits.get_by_key("veteran").is_some()
        {
            p.traits.push(Value::String("veteran".to_owned()));
            p.extras
                .insert("veteran_since_year".to_owned(), json!(year));
            updated += 1;
        }
    }
    updated
}

/// Real `S10_news`: promotes notable seasonal events into structured headlines (0 RNG draws).
pub(super) fn run_s10_news(
    db: &WorldDb,
    prev_event_max: u32,
    ctx: &mut sim_world::TickCtx,
) -> usize {
    let next_max = db.events.next_id();
    let mut added = 0usize;
    for raw_eid in prev_event_max..next_max {
        let Some(eid) = EventId::from_u32(raw_eid) else {
            continue;
        };
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        if ev.news != Some(true) || ev.text.trim().is_empty() {
            continue;
        }
        if added < 16 {
            let cat = ev.event_type.as_deref().unwrap_or("chronicle");
            ctx.news.push(NewsEntry {
                category: cat.to_owned(),
                text_markup: ev.text.clone(),
                entity_ids: ev
                    .people
                    .iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect(),
            });
            added += 1;
        }
    }
    added
}
