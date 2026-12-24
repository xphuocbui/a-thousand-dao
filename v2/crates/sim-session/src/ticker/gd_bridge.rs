//! `GameData`-to-runtime converters and live `S9_traits` / `S10_news` hooks for `WorldTicker`.

use serde_json::{Value, json};
use sim_combat::ranking::{PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::Profile;
use sim_core::{EventId, PersonId};
use sim_data::GameData;
use sim_state::WorldDb;
use sim_story::cast_life::{CastArrivalDef, CourtshipArcDef, convert_cast_life};
use sim_story::quests::QuestTemplate;
use sim_story::scripted::{ScriptedEventDef, convert_scripted_events};
use sim_world::NewsEntry;
use sim_world::rating_bg_compile::{PairJob, RatingBudgetConfig, SeasonBatchInput};

use crate::views::fight::fight_compile::{
    CompileGraphs, compile_person_profile_with_env, get_or_compile_combat_env_arc,
};

/// Converts loaded `gd.scripted_events` preserving FULL mutations, VI/EN text, and flags.
pub(super) fn scripted_defs_from_gd(gd: &GameData) -> Vec<ScriptedEventDef> {
    convert_scripted_events(gd)
}

/// Converts loaded `gd.cast_life_events` into `(arrivals, courtships)` for `S8_cast_life`.
pub(super) fn cast_life_from_gd(gd: &GameData) -> (Vec<CastArrivalDef>, Vec<CourtshipArcDef>) {
    convert_cast_life(gd)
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

/// Pre-warms the compiled combat library & constants once during `ensure_gd_caches`.
pub(super) fn warm_combat_env(
    gd: &GameData,
) -> Option<(
    std::sync::Arc<sim_combat::types::Constants>,
    std::sync::Arc<sim_combat::compiler::LibraryData>,
)> {
    get_or_compile_combat_env_arc(gd).ok()
}

/// Builds the static 5-realm ratings ladder once during `ensure_gd_caches` (zero per-tick rebuilds).
pub(super) fn build_static_ratings_ladder(
    gd: &GameData,
) -> Option<sim_combat::ranking::LadderData> {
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
    build_ladder_data(&refs, ladders, -8, 8, 16).ok()
}

/// Pre-cached graphs, rule configs, combat env, and ratings ladder passed from `WorldTickerRuntime`.
pub(super) struct CachedRatingsEnv<'a> {
    pub(super) combat_env: Option<(
        &'a sim_combat::types::Constants,
        &'a sim_combat::compiler::LibraryData,
    )>,
    pub(super) ladder: Option<&'a sim_combat::ranking::LadderData>,
    pub(super) dao_graph: Option<&'a sim_rules::dao::tree::DaoDoGraph>,
    pub(super) mastery_idx: Option<&'a sim_rules::dao::mastery::MasteryIndex>,
    pub(super) way_catalog: Option<&'a sim_rules::dao::way::DaoWayCatalog>,
    pub(super) equip_config: Option<&'a sim_rules::items::EquipConfig>,
    pub(super) cong_phap_config: Option<&'a sim_rules::cultivation::cong_phap::CongPhapConfig>,
    pub(super) trait_effects: Option<&'a sim_rules::character::traits::TraitEffects>,
}

/// Builds an amortized live `T-1` ratings batch by compiling REAL living `WorldDb` fighters
/// through `compile_person_profile_with_env` (zero synthetic dummy stats, zero `LibraryData` clone).
pub(super) fn build_live_ratings_batch(
    db: &WorldDb,
    gd: &GameData,
    panel_ids: &[PersonId],
    cached: CachedRatingsEnv<'_>,
    seed: u64,
    abs_s: i64,
) -> Option<SeasonBatchInput> {
    if panel_ids.is_empty() {
        return None;
    }
    let fallback_env;
    let (k, lib) = match cached.combat_env {
        Some(pair) => pair,
        None => {
            fallback_env = get_or_compile_combat_env_arc(gd).ok()?;
            (fallback_env.0.as_ref(), fallback_env.1.as_ref())
        }
    };
    let graphs = CompileGraphs {
        dao_graph: cached.dao_graph,
        mastery_idx: cached.mastery_idx,
        way_catalog: cached.way_catalog,
        equip_config: cached.equip_config,
        cong_phap_config: cached.cong_phap_config,
        trait_effects: cached.trait_effects,
    };
    let slice_len = panel_ids.len().min(1);
    let offset = ((abs_s / 4).max(0) as usize * slice_len) % panel_ids.len();
    let mut profiles = Vec::with_capacity(slice_len);
    let mut panel_jobs = Vec::with_capacity(slice_len);
    for i in 0..slice_len {
        let pid = panel_ids[(offset + i) % panel_ids.len()];
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let Ok(prof) = compile_person_profile_with_env(p, db, gd, k, lib, graphs) else {
            continue;
        };
        let r = prof.realm.min(4);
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
    let ladder = match cached.ladder {
        Some(l) => l.clone(),
        None => build_static_ratings_ladder(gd)?,
    };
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
        constants: k.clone(),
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
