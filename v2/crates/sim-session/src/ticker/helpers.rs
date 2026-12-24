//! Helper routines for the 32-hook `WorldTicker` season pipeline.

use serde_json::Value;
use sim_api::{AudioCue, NewsRowDto, PendingBlockerDto};
use sim_core::{EventId, IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_data::GameData;
use sim_rules::character::rules::lifespan_max;
use sim_rules::character::stat_sheet_phases::build as build_stat_sheet;
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::cultivation::rules::{cultivation_rate, tu_vi_step_plan};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_story::quests::{check_quest_deadlines, default_templates, refresh_place_board};
use sim_world::NewsEntry;
use sim_world::auctions::reconcile_player_refunds;
use sim_world::demographics::admission::{AdmissionConfig, allocate_claims};
use sim_world::economy::tick_manual_leaks;
use sim_world::sects::members::{join_sect, leave_sect};

/// Number of seasons per calendar year when `GameData` is absent.
const DEFAULT_SEASONS_PER_YEAR: u32 = 4;

pub(super) fn mortal_pre_tick(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
    mode: &str,
    spy: u32,
) -> bool {
    let cultivating = mode == "cultivate" || mode == "closed_door";
    let closed_door = mode == "closed_door";
    let mut hit_pinnacle = false;

    if let Some(data) = gd {
        let snapshot = db.people.get(player_id).cloned();
        if let Some(person) = snapshot {
            let sheet = build_stat_sheet(data, &person, &[]);
            if cultivating || mode == "travel" {
                let density = person
                    .location_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                    .and_then(|pl| db.places.get(pl))
                    .and_then(|pl| {
                        pl.qi
                            .as_ref()
                            .and_then(|q| q.get("land_density"))
                            .and_then(Value::as_f64)
                            .or(pl.density)
                    })
                    .unwrap_or(1.0)
                    .max(0.1);
                let cp_cfg = CongPhapConfig::default();
                let rate =
                    cultivation_rate(&person, data, &sheet, density, closed_door, 1.0, &cp_cfg)
                        .total;
                let share = if mode == "travel" { 0.35 } else { 1.0 };
                let gain = (rate * share).max(0.0);
                let plan = tu_vi_step_plan(&person, data, gain);
                if let Some(p) = db.people.get_mut(player_id) {
                    p.tu_vi = plan.tu_vi;
                    p.level = plan.level;
                    p.level_peak = p.level_peak.max(plan.level);
                    p.stage = plan.stage;
                    if plan.tree_points_gained > 0 {
                        p.tree_points = Some(p.tree_points.unwrap_or(0) + plan.tree_points_gained);
                    }
                }
                hit_pinnacle = plan.at_bottleneck || plan.capped;
            }
        }
    }

    if let Some(p) = db.people.get_mut(player_id) {
        p.dan_doc = (p.dan_doc - 1.5).max(0.0);
        p.tam_ma = (p.tam_ma - 1.0).max(0.0);
        p.vitality = (p.vitality + 0.05).clamp(0.0, 1.0);
        let aging = if closed_door { 0.85 } else { 1.0 };
        p.age += aging / f64::from(spy.max(1));
    }
    hit_pinnacle
}

pub(super) struct PostTickArgs<'a> {
    pub(super) db: &'a mut WorldDb,
    pub(super) gd: Option<&'a GameData>,
    pub(super) session: &'a mut SessionState,
    pub(super) player_id: Option<PersonId>,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) abs_s: i64,
    pub(super) seed: u64,
    pub(super) seed_str: &'a str,
    pub(super) observer_only: bool,
}

pub(super) fn reconcile_post_tick(args: PostTickArgs<'_>, died: &mut bool) {
    let PostTickArgs {
        db,
        gd,
        session,
        player_id,
        year,
        season,
        abs_s,
        seed,
        seed_str,
        observer_only,
    } = args;
    let _ = tick_manual_leaks(db, abs_s, seed_str);

    if observer_only {
        return;
    }
    let Some(pid) = player_id else {
        return;
    };

    // Release player from fallen sect before quests/views run.
    let fallen_sid = db
        .people
        .get(pid)
        .and_then(|p| p.parsed_sect_id())
        .filter(|&sid| {
            db.sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref() == Some("fallen"))
        });
    if let Some(sid) = fallen_sid {
        let _ = leave_sect(db, sid, pid, true);
        if let Some(p) = db.people.get_mut(pid) {
            p.last_sect_id = Some(sid.to_string());
        }
    }

    let _ = reconcile_player_refunds(db, pid);
    let _ = check_quest_deadlines(db, abs_s);

    if let Some(loc) = db.people.get(pid).and_then(|p| p.location_id.clone())
        && !loc.is_empty()
    {
        let realm = db.people.get(pid).map_or(0, |p| p.realm_index);
        let q_tpls = default_templates();
        let _ = refresh_place_board(db, &loc, &q_tpls, realm, seed, abs_s, 3);
    }

    if let Some(data) = gd
        && let Some(person) = db.people.get(pid).cloned()
    {
        let sheet = build_stat_sheet(data, &person, &[]);
        let max_life = lifespan_max(&person, data, &sheet).total.max(0.0);
        if person.alive && person.age >= max_life {
            let _ = db.set_person_alive(pid, false);
            session.life_over = true;
            session.epitaph = format!("Lifespan exhausted at age {}", person.age as i64);
            *died = true;
            let raw_eid = db.alloc_id("events");
            if let Some(eid) = EventId::from_u32(raw_eid) {
                db.upsert_event(
                    eid,
                    sim_data::EventRecord {
                        id: eid.to_string(),
                        year: i64::from(year),
                        season: i64::from(season),
                        event_type: Some("player_old_age_death".to_owned()),
                        text: session.epitaph.clone(),
                        news: Some(true),
                        people: vec![Value::String(pid.to_string())],
                        ..sim_data::EventRecord::default()
                    },
                );
            }
        }
    }
}

pub(super) fn run_s4_admission(db: &mut WorldDb, cfg: &AdmissionConfig) {
    let mut active_sects: Vec<(SectId, sim_data::SectRecord)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(id, s)| (id, s.clone()))
        .collect();
    active_sects.sort_by(|a, b| a.0.cmp_numeric(b.0));
    if active_sects.is_empty() {
        return;
    }

    let mut claims: OrdMap<SectId, usize> = OrdMap::new();
    for &(sid, ref srec) in &active_sects {
        let cap = srec.capacity.unwrap_or(16.0).max(0.0) as usize;
        let cur = db.by_sect(sid).len();
        if cur < cap {
            claims.insert(sid, (cap - cur).min(2));
        }
    }
    if claims.is_empty() {
        return;
    }

    let pool_records: Vec<(PersonId, sim_data::PersonRecord)> = db
        .living()
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            (p.alive
                && !p.is_player
                && !p.is_beast
                && p.sect_id.as_deref().is_none_or(str::is_empty))
            .then(|| (pid, p.clone()))
        })
        .collect();
    if pool_records.is_empty() {
        return;
    }

    let sect_refs: Vec<(SectId, &sim_data::SectRecord)> =
        active_sects.iter().map(|(id, s)| (*id, s)).collect();
    let pool_refs: Vec<(PersonId, &sim_data::PersonRecord)> =
        pool_records.iter().map(|(id, p)| (*id, p)).collect();
    let res = allocate_claims(cfg, &sect_refs, &claims, &pool_refs);
    for (sid, pids) in res.admitted.iter() {
        for &pid in pids {
            let _ = join_sect(db, *sid, pid, "ngoai_mon");
        }
    }
}

pub(super) fn collect_npc_beast_ids(db: &WorldDb, player_id: Option<PersonId>) -> Vec<PersonId> {
    let player_key = player_id.map(|p| p.to_string());
    db.living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people.get(pid).is_some_and(|p| {
                p.alive
                    && p.is_beast
                    && player_key
                        .as_deref()
                        .is_none_or(|pk| p.owner_id.as_deref() != Some(pk))
            })
        })
        .collect()
}

pub(super) fn collect_new_event_ids(db: &WorldDb, prev_next_id: u32) -> Vec<EventId> {
    db.events
        .iter()
        .filter_map(|(eid, _)| (eid.get() >= prev_next_id).then_some(eid))
        .collect()
}

pub(super) fn seasons_per_year(gd: Option<&GameData>) -> u32 {
    gd.and_then(|d| {
        d.cultivation_realms_meta
            .sections
            .get(&"cultivation_rules".to_owned())
            .and_then(|s| s.as_map())
            .and_then(|m| m.get(&"seasons_per_year".to_owned()))
            .and_then(sim_data::DataVal::as_i64)
    })
    .and_then(|v| u32::try_from(v.max(1)).ok())
    .unwrap_or(DEFAULT_SEASONS_PER_YEAR)
}

pub(super) fn abs_season(year: i32, season: u32, spy: u32) -> i64 {
    i64::from(year) * i64::from(spy.max(1)) + i64::from(season)
}

pub(super) fn active_player_id(
    session: &SessionState,
    db: &WorldDb,
    observer_only: bool,
) -> Option<PersonId> {
    if observer_only {
        return None;
    }
    session
        .player_id
        .parse::<PersonId>()
        .ok()
        .filter(|&pid| db.people.get(pid).is_some_and(|p| p.alive))
}

pub(super) fn detect_blocker(
    session: &SessionState,
    db: &WorldDb,
    player_id: Option<PersonId>,
) -> Option<PendingBlockerDto> {
    if !session.pending_event.is_null() {
        return Some(PendingBlockerDto {
            kind: "event".to_owned(),
            target_id: session.player_id.clone(),
            title: "Pending event choice".to_owned(),
        });
    }
    if !session.pending_tribulation_reward.is_null() {
        return Some(PendingBlockerDto {
            kind: "tribulation".to_owned(),
            target_id: session.player_id.clone(),
            title: "Tribulation reward waiting".to_owned(),
        });
    }
    if let Some(pid) = player_id {
        let p_str = pid.to_string();
        for (_, auc) in db.auctions.iter() {
            if auc.status == "open"
                && auc.lots.iter().any(|l| {
                    l.get("consignor_id").and_then(Value::as_str) == Some(p_str.as_str())
                        || l.get("leader_id").and_then(Value::as_str) == Some(p_str.as_str())
                })
            {
                return Some(PendingBlockerDto {
                    kind: "auction".to_owned(),
                    target_id: auc.id.clone(),
                    title: format!("Open auction at {}", auc.place_name),
                });
            }
        }
    }
    None
}

pub(super) fn news_to_dtos(year: i32, season: u32, news: &[NewsEntry]) -> Vec<NewsRowDto> {
    news.iter()
        .take(24)
        .enumerate()
        .map(|(i, n)| NewsRowDto {
            id: format!("n_{year}_{season}_{i}"),
            year,
            season,
            category: n.category.clone(),
            text_markup: n.text_markup.clone(),
            entity_ids: n.entity_ids.clone(),
        })
        .collect()
}

pub(super) fn build_season_audio_cues(
    season: u32,
    year_rolled: bool,
    died: bool,
    blocker: &Option<PendingBlockerDto>,
) -> Vec<AudioCue> {
    let mut cues = vec![AudioCue::SeasonAdvance { season }];
    if year_rolled {
        cues.push(AudioCue::UiClick {
            cue_id: "year_chime".to_owned(),
        });
    }
    if died {
        cues.push(AudioCue::UiClick {
            cue_id: "life_end_bell".to_owned(),
        });
    } else if blocker.is_some() {
        cues.push(AudioCue::UiClick {
            cue_id: "blocker_alert".to_owned(),
        });
    }
    cues
}
