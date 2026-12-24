//! Helper routines for the 32-hook `WorldTicker` season pipeline.

use serde_json::{Value, json};
use sim_api::{AudioCue, NewsRowDto, PendingBlockerDto};
use sim_core::{EventId, GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{DataVal, EventRecord, GameData};
use sim_rules::character::rules::lifespan_max;
use sim_rules::character::stat_sheet_phases::build as build_stat_sheet;
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::cultivation::rules::{cultivation_rate, tu_vi_step_plan};
use sim_state::{Holder, MoneyCause, SessionState, WorldDb, parse_prefixed_id};
use sim_story::quests::{check_quest_deadlines, default_templates, refresh_place_board};
use sim_world::NewsEntry;
use sim_world::auctions::reconcile_player_refunds;
use sim_world::demographics::admission::{AdmissionConfig, allocate_claims};
use sim_world::economy::tick_manual_leaks;
use sim_world::provinces::cave_abode::work_def;
use sim_world::sects::members::{change_standing, disciple_errand_params, join_sect, leave_sect};

use super::gd_bridge::quest_templates_from_gd;

/// Number of seasons per calendar year when `GameData` is absent.
const DEFAULT_SEASONS_PER_YEAR: u32 = 4;

pub(super) struct PreTickArgs<'a> {
    pub(super) mode: &'a str,
    pub(super) spy: u32,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) seed: u64,
}

pub(super) fn mortal_pre_tick(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
    args: PreTickArgs<'_>,
) -> bool {
    let mode = args.mode;
    let spy = args.spy;
    let year = args.year;
    let season = args.season;
    let seed = args.seed;
    let cultivating = mode == "cultivate" || mode == "closed_door";
    let closed_door = mode == "closed_door";
    let mut hit_pinnacle = false;

    // 1. Abode works/formations density bonus + upkeep & bloodline bonus.
    let (abode_bonus, abode_upkeep, bloodline_mult) =
        compute_player_pre_tick_mods(db, gd, player_id);
    if abode_upkeep > 0.0 {
        let holder = if db.ledger.player_id() == Some(player_id) {
            Holder::Player
        } else {
            Holder::Npc(player_id)
        };
        let pay = abode_upkeep.min(db.ledger.balance(&holder).max(0.0));
        if pay > 0.0 {
            let _ = db.ledger.burn(&holder, pay, &MoneyCause::Abode);
        }
    }

    // 2. Cultivation & tu_vi progression (including blessed_bloodline + abode density).
    if let Some(data) = gd {
        let snapshot = db.people.get(player_id).cloned();
        if let Some(person) = snapshot {
            let sheet = build_stat_sheet(data, &person, &[]);
            if cultivating || mode == "travel" {
                let base_density = person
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
                    .unwrap_or(1.0);
                let density = (base_density + abode_bonus).max(0.1);
                let cp_cfg = CongPhapConfig::default();
                let mut rate =
                    cultivation_rate(&person, data, &sheet, density, closed_door, 1.0, &cp_cfg)
                        .total;
                rate *= bloodline_mult;
                if person
                    .extras
                    .get(&"utility_talisman:cultivate".to_owned())
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
                {
                    rate *= 1.15;
                }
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

    // 3. Herb plot growth, temporary buff decay, aging, and multi-season travel advancement.
    let mut arrived_dest: Option<PlaceId> = None;
    let mut travel_hazard_hit = 0.0_f64;
    if let Some(p) = db.people.get_mut(player_id) {
        p.dan_doc = (p.dan_doc - 1.5).max(0.0);
        p.tam_ma = (p.tam_ma - 1.0).max(0.0);
        p.vitality = (p.vitality + 0.05).clamp(0.0, 1.0);
        let aging = if closed_door { 0.85 } else { 1.0 };
        p.age += aging / f64::from(spy.max(1));

        // Grow planted herb plots every season (marks ripe once age >= mature_age).
        if let Some(Value::Array(plots)) = p.extras.get_mut(&"herb_plots".to_owned()) {
            let growth_mult = 1.0
                + if abode_bonus > 0.0 {
                    (abode_bonus * 0.25).min(0.5)
                } else {
                    0.0
                };
            for slot in plots.iter_mut() {
                if let Some(obj) = slot.as_object_mut() {
                    let age = obj.get("age").and_then(Value::as_f64).unwrap_or(0.0);
                    let mature = obj.get("mature_age").and_then(Value::as_f64).unwrap_or(4.0);
                    let next_age = (age + growth_mult).min(mature + 16.0);
                    obj.insert("age".to_owned(), json!(next_age));
                    obj.insert("ripe".to_owned(), Value::Bool(next_age >= mature));
                }
            }
        }

        // Decay temporary buffs.
        if let Some(Value::Array(buffs)) = p.extras.get_mut(&"temp_buffs".to_owned()) {
            buffs.retain_mut(|b| {
                if let Some(obj) = b.as_object_mut() {
                    let left = obj.get("seasons_left").and_then(Value::as_i64).unwrap_or(0);
                    if left <= 1 {
                        return false;
                    }
                    obj.insert("seasons_left".to_owned(), json!(left - 1));
                    true
                } else {
                    false
                }
            });
        }

        // Advance active multi-season travel job.
        if let Some(mut job) = p
            .extras
            .get(&"travel_job".to_owned())
            .and_then(Value::as_object)
            .cloned()
        {
            let rem = job.get("seasons_left").and_then(Value::as_i64).unwrap_or(1) - 1;
            let hazard = job
                .get("hazard_rate")
                .and_then(Value::as_f64)
                .unwrap_or(0.05);
            let mut trng =
                GodotPcg32::keyed_str(&format!("travel_hz:{seed}:{year}:{season}:{player_id}"));
            if f64::from(trng.randf()) < hazard.clamp(0.0, 0.7) {
                travel_hazard_hit = 0.08;
                p.vitality = (p.vitality - travel_hazard_hit).clamp(0.05, 1.0);
            }
            if rem <= 0 {
                if let Some(dest_s) = job.get("dest_id").and_then(Value::as_str) {
                    arrived_dest = parse_prefixed_id::<PlaceId>("l", dest_s);
                }
                p.extras.shift_remove(&"travel_job".to_owned());
            } else {
                job.insert("seasons_left".to_owned(), json!(rem));
                p.extras.insert("travel_job".to_owned(), Value::Object(job));
            }
        }
    }
    let _ = travel_hazard_hit;
    if let Some(dest) = arrived_dest {
        let _ = db.set_person_location(player_id, Some(dest));
        // Relocate living owned spirit beasts alongside the player.
        let beasts: Vec<PersonId> = db
            .people
            .get(player_id)
            .map(|p| {
                p.beasts
                    .iter()
                    .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                    .collect()
            })
            .unwrap_or_default();
        for bid in beasts {
            if db.people.get(bid).is_some_and(|b| b.alive) {
                let _ = db.set_person_location(bid, Some(dest));
            }
        }
    }

    // 4. Advance active disciple errands & pay completion rewards.
    resolve_disciple_errands(db, gd, player_id);

    // 5. Annual sect stipend payout (Spring, season == 0).
    if season == 0 {
        pay_player_sect_stipend(db, gd, player_id);
    }

    hit_pinnacle
}

fn compute_player_pre_tick_mods(
    db: &WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
) -> (f64, f64, f64) {
    let Some(p) = db.people.get(player_id) else {
        return (0.0, 0.0, 1.0);
    };
    let (mut bonus, mut upkeep) = (0.0_f64, 0.0_f64);
    if let Some(Value::Array(works)) = p.extras.get(&"abode_works".to_owned()) {
        for wid in works.iter().filter_map(Value::as_str) {
            if let Some(def) = gd.and_then(|d| work_def(d, wid)) {
                bonus += if def.get("stat").and_then(DataVal::as_str) == Some("density") {
                    def.get("per_level")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(0.02)
                } else {
                    0.0
                };
                upkeep += def.get("upkeep").and_then(DataVal::as_f64).unwrap_or(0.0);
            } else if matches!(wid, "spirit_grove" | "qi_channel" | "focus_array") {
                bonus += 0.04;
            }
        }
    }
    if let Some(Value::Array(forms)) = p.extras.get(&"abode_formations".to_owned()) {
        for fid in forms.iter().filter_map(Value::as_str) {
            bonus += gd
                .and_then(|d| d.crafting_formations.formations.get_by_key(fid))
                .map_or(if fid == "tu_linh" { 0.08 } else { 0.0 }, |f| {
                    if f.stat.contains("density") || f.stat.contains("cultivation") {
                        f.per_level
                    } else {
                        0.0
                    }
                });
        }
    }
    let bl = p
        .extras
        .get(&"blessed_bloodline".to_owned())
        .and_then(|v| v.get("cult_bonus")?.as_f64())
        .map_or(1.0, |b| 1.0 + b);
    (bonus, upkeep, bl)
}

fn resolve_disciple_errands(db: &mut WorldDb, gd: Option<&GameData>, master_id: PersonId) {
    let mut completed = Vec::new();
    let master_sect = db.people.get(master_id).and_then(|p| p.parsed_sect_id());
    let me = master_id.to_string();
    let disciples: Vec<PersonId> = db
        .ties_by_person(master_id)
        .iter()
        .filter_map(|&tid| {
            let t = db
                .ties
                .get(tid)
                .filter(|t| t.pin.as_ref().and_then(|p| p.get("su_do")).is_some())?;
            (if t.a == me { &t.b } else { &t.a })
                .parse::<PersonId>()
                .ok()
        })
        .collect();
    for did in disciples {
        let Some(d) = db.people.get_mut(did) else {
            continue;
        };
        let Some(kind) = d
            .extras
            .get(&"active_errand".to_owned())
            .and_then(Value::as_str)
            .map(str::to_owned)
        else {
            continue;
        };
        let left = d
            .extras
            .get(&"errand_seasons_left".to_owned())
            .and_then(Value::as_i64)
            .unwrap_or(1)
            - 1;
        if left <= 0 {
            d.extras.shift_remove(&"active_errand".to_owned());
            d.extras.shift_remove(&"errand_seasons_left".to_owned());
            completed.push((did, kind, d.realm_index, master_sect));
        } else {
            d.extras
                .insert("errand_seasons_left".to_owned(), json!(left));
        }
    }
    for (did, kind, realm_idx, sid_opt) in completed {
        let (lt, cp, _) = gd.map_or((15.0 * (1.0 + realm_idx as f64), 8.0, 2), |d| {
            disciple_errand_params(d, realm_idx, &kind)
        });
        if let Some(sid) = sid_opt {
            pay_from_sect(db, sid, lt, "errand");
            let _ = change_standing(db, sid, master_id, 1.0, cp);
        }
        if let Some(d) = db.people.get_mut(did) {
            d.tu_vi += 10.0;
        }
    }
}

fn pay_from_sect(db: &mut WorldDb, sid: SectId, amt: f64, cause: &str) {
    let pay = amt.min(db.ledger.balance(&Holder::Sect(sid)).max(0.0));
    if pay > 0.0 {
        let _ = db.ledger.transfer(
            &Holder::Sect(sid),
            &Holder::Player,
            pay,
            &MoneyCause::Moved(cause.to_owned()),
        );
    }
}

fn pay_player_sect_stipend(db: &mut WorldDb, gd: Option<&GameData>, player_id: PersonId) {
    let Some((sid, realm_idx, rank)) = db.people.get(player_id).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            p.realm_index.clamp(0, 4) as usize,
            p.sect_rank
                .clone()
                .unwrap_or_else(|| "ngoai_mon".to_owned()),
        ))
    }) else {
        return;
    };
    let slug = gd
        .and_then(|d| {
            d.realms
                .iter()
                .nth(realm_idx)
                .map(|(_, _, r)| r.id.as_str())
        })
        .unwrap_or(["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"][realm_idx]);
    let cfg = gd.and_then(|d| d.session_actions.sections.get(&"sect".to_owned()));
    let num =
        |k: &str, sub: &str, fb: f64| cfg.and_then(|s| s.get(k)?.get(sub)?.as_f64()).unwrap_or(fb);
    pay_from_sect(
        db,
        sid,
        num(
            "stipend_per_year_by_realm",
            slug,
            [12.0, 80.0, 200.0, 1_300.0, 10_000.0][realm_idx],
        ) * num("stipend_rank_mult", &rank, 1.0),
        "stipend",
    );
    let _ = change_standing(
        db,
        sid,
        player_id,
        0.5,
        num("stipend_contribution_per_year_by_rank", &rank, 10.0),
    );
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

    // Consume God Mode forced world cycles into real world state & headlines.
    consume_forced_world_cycles(db, year, season);
    // Rotate evergreen open tournament flag deterministically every 20 seasons.
    let tournament_open = (abs_s % 20) < 4;
    if let Some(ledgers) = db.world.w_world_ledgers.as_mut() {
        let cur = ledgers
            .get(&"open_tournament".to_owned())
            .and_then(Value::as_bool);
        if cur != Some(tournament_open) {
            ledgers.insert("open_tournament".to_owned(), Value::Bool(tournament_open));
        }
    }

    if observer_only {
        return;
    }
    let Some(pid) = player_id else {
        return;
    };

    // Consume God Mode `forced_arc_family` & `tribulation_queued` flags on player.
    consume_god_mode_player_flags(db, session, pid, year, season, abs_s);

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
        let q_tpls = gd
            .map(quest_templates_from_gd)
            .filter(|v| !v.is_empty())
            .unwrap_or_else(default_templates);
        let _ = refresh_place_board(db, &loc, &q_tpls, realm, seed, abs_s, 3);
    }

    if let Some(data) = gd
        && let Some(person) = db.people.get(pid).cloned()
    {
        evaluate_achievements(db, data, pid, &person);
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
                    EventRecord {
                        id: eid.to_string(),
                        year: i64::from(year),
                        season: i64::from(season),
                        event_type: Some("player_old_age_death".to_owned()),
                        text: session.epitaph.clone(),
                        news: Some(true),
                        people: vec![Value::String(pid.to_string())],
                        ..EventRecord::default()
                    },
                );
            }
        }
    }
}

fn consume_forced_world_cycles(db: &mut WorldDb, year: i32, season: u32) {
    let forced = db
        .world
        .w_world_ledgers
        .as_mut()
        .and_then(|l| l.shift_remove(&"forced_cycles".to_owned()))
        .and_then(|v| v.as_array().cloned())
        .unwrap_or_default();
    for entry in forced {
        let cid = entry
            .get("cycle_id")
            .and_then(Value::as_str)
            .unwrap_or("secret_realm");
        if (cid == "tournament" || cid == "evergreen_tournament")
            && let Some(ledgers) = db.world.w_world_ledgers.as_mut()
        {
            ledgers.insert("open_tournament".to_owned(), Value::Bool(true));
        }
        let eid_raw = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(eid_raw) {
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: Some(format!("world_cycle_{cid}")),
                    text: format!("A forced world cycle ({cid}) swept across the continent."),
                    news: Some(true),
                    ..EventRecord::default()
                },
            );
        }
    }
}

fn consume_god_mode_player_flags(
    db: &mut WorldDb,
    session: &mut SessionState,
    pid: PersonId,
    year: i32,
    season: u32,
    abs_s: i64,
) {
    let forced_arc = db
        .people
        .get_mut(pid)
        .and_then(|p| p.extras.shift_remove(&"forced_arc_family".to_owned()))
        .and_then(|v| v.as_str().map(str::to_owned));
    if let Some(fam) = forced_arc {
        let arc_map = db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
        let mut arcs = arc_map
            .get(&"arcs".to_owned())
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        arcs.push(json!({
            "id": format!("arc_divine_{abs_s}_{pid}"),
            "family": fam,
            "state": "SEEDED",
            "lead_a": pid.to_string(),
            "stage": 1,
            "stage_started_season": abs_s,
            "divine": true,
        }));
        arc_map.insert("arcs".to_owned(), Value::Array(arcs));
    }
    let trib_q = db
        .people
        .get_mut(pid)
        .and_then(|p| p.extras.shift_remove(&"tribulation_queued".to_owned()))
        .and_then(|v| v.as_bool())
        .unwrap_or(false);
    if trib_q && session.pending_tribulation_reward.is_null() {
        session.pending_tribulation_reward = json!({
            "source": "queued",
            "person_id": pid.to_string(),
            "year": year,
            "season": season,
        });
    }
}

fn evaluate_achievements(
    db: &mut WorldDb,
    gd: &GameData,
    pid: PersonId,
    person: &sim_data::PersonRecord,
) {
    if gd.meta_achievements.achievements.is_empty() {
        return;
    }
    let mut unlocked: Vec<String> = person
        .extras
        .get(&"achievements_unlocked".to_owned())
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let variant_count = person
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("variants")?.as_object())
        .map_or(0, serde_json::Map::len);
    let node_count = person.tree_nodes.len();
    let mut changed = false;
    for (_, _, ach) in gd.meta_achievements.achievements.iter() {
        if unlocked.contains(&ach.id) {
            continue;
        }
        let cond = &ach.condition;
        let hit = match cond
            .get(&"type".to_owned())
            .and_then(DataVal::as_str)
            .unwrap_or("")
        {
            "realm" => {
                let target = cond
                    .get(&"realm".to_owned())
                    .and_then(DataVal::as_str)
                    .unwrap_or("");
                let idx = gd
                    .realms
                    .iter()
                    .find(|(_, _, r)| r.id == target)
                    .map_or(99, |(i, _, _)| i.index() as i64);
                person.realm_index >= idx
            }
            "bien_di" => {
                variant_count
                    >= cond
                        .get(&"count".to_owned())
                        .and_then(DataVal::as_i64)
                        .unwrap_or(1) as usize
            }
            "nodes" => {
                node_count
                    >= cond
                        .get(&"count".to_owned())
                        .and_then(DataVal::as_i64)
                        .unwrap_or(1) as usize
            }
            "age" => {
                person.age
                    >= cond
                        .get(&"age".to_owned())
                        .and_then(DataVal::as_f64)
                        .unwrap_or(100.0)
            }
            _ => false,
        };
        if hit {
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
            .and_then(DataVal::as_i64)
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
    let p_str = player_id?.to_string();
    db.auctions.iter().find_map(|(_, a)| {
        (a.status == "open"
            && a.lots.iter().any(|l| {
                l.get("consignor_id").and_then(Value::as_str) == Some(&p_str)
                    || l.get("leader_id").and_then(Value::as_str) == Some(&p_str)
            }))
        .then(|| PendingBlockerDto {
            kind: "auction".to_owned(),
            target_id: a.id.clone(),
            title: format!("Open auction at {}", a.place_name),
        })
    })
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
