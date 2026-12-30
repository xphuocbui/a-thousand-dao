//! Helper routines for the 32-hook `WorldTicker` season pipeline.

use serde_json::{Value, json};
use sim_api::{AudioCue, NewsRowDto, PendingBlockerDto};
use sim_core::{EventId, GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{DataVal, GameData};
use sim_rules::character::LinhCan;
use sim_rules::character::rules::{
    dan_doc_decay as rule_dan_doc_decay, herb_growth as rule_herb_growth, lifespan_max,
};
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::cultivation::cong_phap_progress::season_tick_with_gd as cong_phap_season_tick_with_gd;
use sim_rules::cultivation::rules::{cultivation_rate, tu_vi_step_plan};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_story::agency::{DynamicAgesConfig, active_era_modifier};
use sim_story::quests::generator::templates_from_game_data;
use sim_story::quests::stages::on_arrive_place;
use sim_story::quests::{check_quest_deadlines, default_templates, refresh_place_board};
use sim_world::NewsEntry;
use sim_world::auctions::reconcile_player_refunds;
use sim_world::demographics::admission::{AdmissionConfig, allocate_claims};
use sim_world::economy::{EconomyConfig, tick_manual_leaks};
use sim_world::sects::members::{join_sect, leave_sect};
use sim_world::ties::ties_ops::TiesConfig;

use super::helpers_cycles::{consume_god_mode_player_flags, evaluate_achievements};
use crate::views::fight::fight_compile::CompileGraphs;
#[path = "helpers_abode_upkeep.rs"]
pub(crate) mod helpers_abode_upkeep;
#[path = "helpers_beasts.rs"]
mod helpers_beasts;
#[path = "helpers_player.rs"]
pub(crate) mod helpers_player;
#[path = "herb_growth.rs"]
pub(crate) mod herb_growth;
#[path = "vendetta_escort.rs"]
pub(crate) mod vendetta_escort;
pub(crate) use super::helpers_state::{
    bump_state_revision, mark_person_visited_and_known, mark_person_visited_and_known_with_gd,
};
pub(crate) use helpers_player::compute_land_match_mult;
pub(super) use helpers_player::pay_player_sect_stipend;
use helpers_player::{
    compute_player_pre_tick_mods, finalize_player_old_age_death, player_study_mult,
    resolve_disciple_errands, step_player_beasts_season, step_player_natal_nourishment,
};

/// Number of seasons per calendar year when `GameData` is absent.
const DEFAULT_SEASONS_PER_YEAR: u32 = 4;

pub(super) struct PreTickArgs<'a> {
    pub(super) mode: &'a str,
    pub(super) spy: u32,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) seed: u64,
    pub(super) session_time_used: f64,
    pub(super) graphs: CompileGraphs<'a>,
    pub(super) da_cfg: &'a DynamicAgesConfig,
    pub(super) session: &'a mut SessionState,
}

pub(super) fn mortal_pre_tick(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
    args: PreTickArgs<'_>,
) -> (bool, bool) {
    let (mode, spy, year, season, seed, graphs, da_cfg) = (
        args.mode,
        args.spy,
        args.year,
        args.season,
        args.seed,
        args.graphs,
        args.da_cfg,
    );
    let session = args.session;
    let cultivating = mode == "cultivate" || mode == "closed_door";
    let closed_door = mode == "closed_door";
    let mut hit_pinnacle = false;
    // RC14-5B-31: transitioning from another live turn mode into closed_door triggers entry warmup.
    if closed_door
        && let Some(p) = db.people.get_mut(player_id)
        && p.extras
            .get("last_turn_mode")
            .and_then(Value::as_str)
            .is_some_and(|m| m != "closed_door")
        && !p.extras.contains_key("cd_warmup")
    {
        p.extras.insert("cd_warmup".to_owned(), Value::Bool(true));
    }

    // 1. MapWorks.upkeep all-or-nothing billing (`RC17-5B-07`) & bloodline bonus
    //    (density comes from canonical `stacked_density`).
    let (_abode_bonus, _abode_upkeep, bloodline_mult) =
        compute_player_pre_tick_mods(db, gd, player_id);
    let pre_upkeep_shortfall =
        helpers_abode_upkeep::step_player_abode_works_upkeep(db, gd, player_id);

    // 2. Technique mastery FIRST (matching `game_session.gd:1570-1579`), then cultivation & tu_vi
    //    using cached `CompileGraphs`, `da_cfg`, capability gates (#7/#8), Great Projects study_mult,
    //    and Storyteller `qi_mult`.
    let mut has_cap7 = false;
    let has_cap8;
    let mut rule_dd_decay_opt: Option<f64> = None;
    let mut rule_herb_growth_opt: Option<f64> = None;
    let mut final_sheet: Option<sim_rules::character::stat_sheet::StatSheet> = None;
    if let Some(data) = gd {
        let snapshot = db.people.get(player_id).cloned();
        if let Some(person) = snapshot {
            let caps = sim_rules::dao::person_capabilities(&person);
            has_cap7 = caps.contains(&7);
            has_cap8 = caps.contains(&8);
            let mut sheet =
                crate::views::fight::fight_compile::build_full_sheet(&person, db, data, graphs);
            let fallback_cp_cfg;
            let cp_cfg = match graphs.cong_phap_config {
                Some(c) => c,
                None => {
                    fallback_cp_cfg = CongPhapConfig::from_game_data(data);
                    &fallback_cp_cfg
                }
            };
            let study_mult = player_study_mult(data, db, player_id, &person);
            let eff_comp = sheet.effective("ngo_tinh", &person);
            let advanced = if let Some(p) = db.people.get_mut(player_id) {
                cong_phap_season_tick_with_gd(p, cp_cfg, eff_comp, cultivating, study_mult, data)
            } else {
                Vec::new()
            };
            let person_after = if !advanced.is_empty() {
                if let Some(updated) = db.people.get(player_id).cloned() {
                    sheet = crate::views::fight::fight_compile::build_full_sheet(
                        &updated, db, data, graphs,
                    );
                    updated
                } else {
                    person
                }
            } else {
                person
            };
            let lc = LinhCan::from_person(&person_after);
            rule_dd_decay_opt = Some(rule_dan_doc_decay(&lc, data, &sheet).total);
            rule_herb_growth_opt = Some(rule_herb_growth(&lc, data, &sheet).total);
            let rem_time = (1.0
                - person_after
                    .season_time_used
                    .unwrap_or(args.session_time_used))
            .clamp(0.0, 1.0);
            let travel_cult = mode == "travel" && has_cap8;
            let at_home =
                person_after.home_id.is_some() && person_after.location_id == person_after.home_id;
            let cd_warmup = person_after
                .extras
                .get("cd_warmup")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let use_cd_bonus = closed_door && at_home && !cd_warmup;
            if (cultivating || travel_cult) && rem_time > 1e-6 {
                let cur_place = person_after
                    .location_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                    .and_then(|pl| db.places.get(pl));
                let land_match_mult =
                    cur_place.map_or(1.0, |pl| compute_land_match_mult(&person_after, data, pl));
                let era_cult = active_era_modifier(db, "cult_mult", da_cfg);
                // RC16-5B-09 / IC-W16-M3-INT-02: single canonical `stacked_density` (includes
                // layer3 `abode_vein_core`, layer2, prebuilt, seat_array, GP, furnish, qi_mult, cap).
                let density =
                    crate::actions::land_density::stacked_density(db, data, &person_after, &sheet)
                        .max(0.1);
                let mut rate = cultivation_rate(
                    &person_after,
                    data,
                    &sheet,
                    density,
                    use_cd_bonus,
                    land_match_mult,
                    cp_cfg,
                )
                .total;
                rate *= bloodline_mult * era_cult;
                // RC5B-P1-05: read Cap #8 `rate_mult` from `dao_do_capabilities.json` (default `0.5`).
                let share = if travel_cult {
                    sim_rules::dao::capability_param_f64(data, 8, "rate_mult", 0.5).clamp(0.0, 1.0)
                } else {
                    1.0
                };
                let gain = (rate * share * rem_time).max(0.0);
                let plan = tu_vi_step_plan(&person_after, data, gain);
                let has_sun_never_sets =
                    sheet.has_held_effect(sim_rules::dao::EFFECT_SUN_NEVER_SETS);
                let max_base_dt = data
                    .character_attributes
                    .sections
                    .get("roll")
                    .and_then(|r| r.get("max"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(100.0);
                if let Some(p) = db.people.get_mut(player_id) {
                    p.tu_vi = plan.tu_vi;
                    p.level = plan.level;
                    p.level_peak = p.level_peak.max(plan.level);
                    p.stage = plan.stage;
                    if plan.tree_points_gained > 0 {
                        p.tree_points = Some(p.tree_points.unwrap_or(0) + plan.tree_points_gained);
                    }
                    // RC5B-P1-05: Sun That Never Sets grants `+1 dao_tam` per cultivating season (capped at 15/realm).
                    if cultivating && has_sun_never_sets {
                        let gained = p
                            .sun_dao_tam_realm_gained
                            .as_ref()
                            .and_then(Value::as_i64)
                            .unwrap_or(0);
                        if gained < 15
                            && let Some(tp) = p.thien_phu.as_mut()
                            && tp.dao_tam < max_base_dt
                        {
                            tp.dao_tam = (tp.dao_tam + 1.0).min(max_base_dt);
                            p.sun_dao_tam_realm_gained = Some(Value::from(gained + 1));
                        }
                    }
                }
                hit_pinnacle = plan.capped;
            }
            final_sheet = Some(sheet);
        }
    }

    // 3. Herb plot growth, temporary buff decay, aging, and multi-season travel advancement.
    let (fb_dd_decay, tam_ma_decay, vit_recov) = gd
        .and_then(|d| d.character_attributes.sections.get("derived"))
        .map_or((1.0, 0.25, 0.25), |dv| {
            (
                dv.get("dan_doc_natural_decay")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0),
                dv.get("tam_ma_natural_decay")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.25),
                dv.get("injury_recovery_frac_per_season")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.25),
            )
        });
    let dan_doc_decay = rule_dd_decay_opt.unwrap_or(fb_dd_decay);
    // RC16-5B-02: oracle `herb_field.gd:220` uses pure `herb_growth` (zero oracle-absent `abode_herb_mult`).
    let growth_mult = rule_herb_growth_opt.unwrap_or(1.0);
    let mut arrived_dest: Option<PlaceId> = None;
    let mut travel_hazard_hit = 0.0_f64;
    let close_restr = db
        .people
        .get(player_id)
        .map(|p| crate::actions::dao::person_way_close_restrictions(p, db, gd, graphs.way_catalog))
        .unwrap_or_default();
    if let Some(p) = db.people.get_mut(player_id) {
        p.dan_doc = (p.dan_doc - dan_doc_decay.max(0.0)).max(0.0);
        if !close_restr.heart_demon_no_decay {
            let next_tm = (p.tam_ma - tam_ma_decay.max(0.0)).max(0.0);
            p.tam_ma = sim_rules::dao::way_closes::apply_heart_demon_floor(
                next_tm,
                close_restr.heart_demon_floor,
            );
        }
        p.vitality = (p.vitality + vit_recov.max(0.0)).clamp(0.0, 1.0);
        // RC5B-P1-05: read Cap #7 `age_mult` from `dao_do_capabilities.json` (default `0.75`),
        // gated on `closed_door && at_home && !cd_warmup`.
        let at_home = p.home_id.is_some() && p.location_id == p.home_id;
        let cd_warmup = p
            .extras
            .get("cd_warmup")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let aging = if closed_door && at_home && !cd_warmup && has_cap7 {
            gd.map_or(0.75, |d| {
                sim_rules::dao::capability_param_f64(d, 7, "age_mult", 0.75)
            })
            .clamp(1e-6, 1.0)
        } else {
            1.0
        };
        if cd_warmup {
            p.extras.shift_remove("cd_warmup");
        }
        p.extras
            .insert("last_turn_mode".to_owned(), Value::String(mode.to_owned()));
        if mode == "explore" {
            let eb = gd
                .and_then(|d| {
                    d.events_templates
                        .random_event_chance
                        .get("explore_bonus")
                        .copied()
                })
                .unwrap_or(0.55);
            p.extras.insert("explore_bonus".to_owned(), json!(eb));
        } else {
            p.extras.shift_remove("explore_bonus");
        }
        // RC14-5B-13: apply 1-season travel hazard AFTER vit_recov so recovery cannot wipe it.
        if let Some(hz) = p
            .extras
            .shift_remove("pending_travel_hazard")
            .and_then(|v| v.as_f64())
            .filter(|v| v.is_finite() && *v > 0.0)
        {
            p.vitality = (p.vitality - hz).clamp(0.05, 1.0);
        }
        if p.injured_this_season == Some(true) {
            p.injured_this_season = Some(false);
        }
        // RC16-5B-16 / IC-W16-M3-INT-02: apply deferred mission vitality injury AFTER vit_recov.
        if let Some(mi) = p
            .extras
            .shift_remove("pending_mission_injury")
            .and_then(|v| v.as_f64())
            .filter(|v| v.is_finite() && *v > 0.0)
        {
            p.vitality = (p.vitality - mi).clamp(0.1, 1.0);
            p.injured_seasons = Some(p.injured_seasons.unwrap_or(0).max(1));
            p.injured_this_season = Some(true);
        }
        p.age += aging / f64::from(spy.max(1));

        // Grow legacy `herb_plots` every season (unbounded aging per `RC16-5B-02`).
        if let Some(Value::Array(plots)) = p.extras.get_mut("herb_plots") {
            for slot in plots.iter_mut() {
                if let Some(obj) = slot.as_object_mut() {
                    let age = obj.get("age").and_then(Value::as_f64).unwrap_or(0.0);
                    let mature = obj.get("mature_age").and_then(Value::as_f64).unwrap_or(4.0);
                    let next_age = age + growth_mult;
                    obj.insert("age".to_owned(), json!(next_age));
                    obj.insert("ripe".to_owned(), Value::Bool(next_age >= mature));
                }
            }
        }

        // Decay temporary buffs.
        if let Some(Value::Array(buffs)) = p.extras.get_mut("temp_buffs") {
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

        // Advance active multi-season travel job ONLY when spending the season traveling (`RC05-P1-30`).
        if mode == "travel"
            && let Some(mut job) = p
                .extras
                .get("travel_job")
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
                let danger = job
                    .get("danger")
                    .and_then(Value::as_f64)
                    .unwrap_or(2.0)
                    .clamp(1.0, 4.0);
                travel_hazard_hit = (0.04 * danger).clamp(0.04, 0.20);
                p.vitality = (p.vitality - travel_hazard_hit).clamp(0.05, 1.0);
            }
            if rem <= 0 {
                if let Some(dest_s) = job.get("dest_id").and_then(Value::as_str) {
                    arrived_dest = parse_prefixed_id::<PlaceId>("l", dest_s);
                }
                p.extras.shift_remove("travel_job");
            } else {
                job.insert("seasons_left".to_owned(), json!(rem));
                p.extras.insert("travel_job".to_owned(), Value::Object(job));
            }
        }
    }
    let _ = travel_hazard_hit;
    // Grow item-backed planted herbs with HerbFit, GP linh_dien, Spirit Garden & Cap #12 (`RC16-5B-02`).
    herb_growth::step_player_herb_growth(db, gd, player_id, final_sheet.as_ref(), growth_mult, spy);
    if let Some(dest) = arrived_dest {
        let dest_s = format!("l{}", dest.get());
        let _ = db.set_person_location(player_id, Some(dest));
        let _ = on_arrive_place(db, player_id, &dest_s);
        mark_person_visited_and_known_with_gd(db, session, gd, player_id, &dest_s);
        let _ = vendetta_escort::handle_travel_arrival(
            db,
            gd,
            session,
            vendetta_escort::ArrivalContext {
                player_id,
                dest,
                year,
                season,
                abs_season: abs_season(year, season, spy),
            },
        );
    }

    // 4. Natal Treasure nourishment (`RC5B-P1-11`) & active disciple errands.
    step_player_natal_nourishment(db, gd, player_id, abs_season(year, season, spy), graphs);
    resolve_disciple_errands(db, gd, player_id);

    (hit_pinnacle, pre_upkeep_shortfall)
}

pub(super) struct PostTickArgs<'a> {
    pub(super) db: &'a mut WorldDb,
    pub(super) gd: Option<&'a GameData>,
    pub(super) session: &'a mut SessionState,
    pub(super) player_id: Option<PersonId>,
    pub(super) year: i32,
    pub(super) season: u32,
    pub(super) abs_s: i64,
    pub(super) spy: u32,
    pub(super) seed: u64,
    pub(super) seed_str: &'a str,
    pub(super) observer_only: bool,
    pub(super) graphs: CompileGraphs<'a>,
    pub(super) ties_cfg: &'a TiesConfig,
    pub(super) econ_cfg: &'a EconomyConfig,
}

pub(super) fn reconcile_post_tick(
    args: PostTickArgs<'_>,
    died: &mut bool,
    upkeep_shortfall: &mut bool,
) {
    let PostTickArgs {
        db,
        gd,
        session,
        player_id,
        year,
        season,
        abs_s,
        spy,
        seed,
        seed_str,
        observer_only,
        graphs,
        ties_cfg,
        econ_cfg,
    } = args;
    let _ = tick_manual_leaks(db, abs_s, seed_str);

    // Unify on canonical `open_tournament_until` (also honoring/clearing legacy `open_tournament_expires`).
    if let Some(ledgers) = db.world.w_world_ledgers.as_mut()
        && let Some(until) = ledgers
            .get("open_tournament_until")
            .or_else(|| ledgers.get("open_tournament_expires"))
            .and_then(Value::as_i64)
        && abs_s >= until
    {
        ledgers.insert("open_tournament".to_owned(), Value::Bool(false));
        ledgers.shift_remove("open_tournament_until");
        ledgers.shift_remove("open_tournament_expires");
    }

    if observer_only {
        return;
    }
    let Some(pid) = player_id else {
        return;
    };

    // Clear per-season explore pulse bonus after S8_event_engine has consumed it (`T-057`).
    if let Some(p) = db.people.get_mut(pid) {
        p.extras.shift_remove("explore_bonus");
    }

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
            .map(templates_from_game_data)
            .filter(|v| !v.is_empty())
            .unwrap_or_else(default_templates);
        let _ = refresh_place_board(db, &loc, &q_tpls, realm, seed, abs_s, 3);
    }

    if let Some(data) = gd {
        // RC17-5B-03 / IC-W17-M2-07: full seasonal player Spirit Beasts & Insect Colonies lifecycle.
        step_player_beasts_season(db, data, pid, spy, graphs);
    }
    // T-045 / RC-034: seasonal residence rent (2-season grace) & yearly standing formation upkeep.
    *upkeep_shortfall |= helpers_abode_upkeep::step_player_formations_and_rent_upkeep(
        db,
        gd,
        pid,
        season == 0,
        abs_s.saturating_sub(1),
    );
    if let Some(data) = gd
        && let Some(person) = db.people.get(pid).cloned()
    {
        evaluate_achievements(db, data, session, pid);
        let sheet = crate::views::fight::fight_compile::build_full_sheet(&person, db, data, graphs);
        let max_life = lifespan_max(&person, data, &sheet).total.max(0.0);
        if person.alive && person.age >= max_life {
            finalize_player_old_age_death(
                db,
                data,
                session,
                &helpers_player::PlayerDeathArgs {
                    pid,
                    person: &person,
                    year,
                    season,
                    ties_cfg,
                    econ_cfg,
                },
            );
            *died = true;
        }
    }
}

pub(super) fn run_s4_admission(db: &mut WorldDb, cfg: &AdmissionConfig) {
    let mut active_sects: Vec<(SectId, &sim_data::SectRecord)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .collect();
    active_sects.sort_by(|a, b| a.0.cmp_numeric(b.0));
    if active_sects.is_empty() {
        return;
    }

    let mut claims: OrdMap<SectId, usize> = OrdMap::new();
    for &(sid, srec) in &active_sects {
        let cap = srec.capacity.unwrap_or(16.0).max(0.0) as usize;
        let cur = db.by_sect(sid).len();
        if cur < cap {
            claims.insert(sid, (cap - cur).min(2));
        }
    }
    if claims.is_empty() {
        return;
    }

    let pool_refs: Vec<(PersonId, &sim_data::PersonRecord)> = db
        .living()
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            (p.alive
                && !p.is_player
                && !p.is_beast
                && p.sect_id.as_deref().is_none_or(str::is_empty))
            .then_some((pid, p))
        })
        .collect();
    if pool_refs.is_empty() {
        return;
    }

    let res = allocate_claims(cfg, &active_sects, &claims, &pool_refs);
    for (sid, pids) in res.admitted.iter() {
        for &pid in pids {
            // T-075: Realm-appropriate admission rank so Nascent Soul / Deity Transformation
            // titans never enter sects as `ngoai_mon` (Outer Disciple).
            let join_rank = match db.people.get(pid).map(|p| p.realm_index).unwrap_or(0) {
                r if r >= 4 => "thai_thuong",
                3 => "truong_lao",
                2 => "noi_mon",
                _ => "ngoai_mon",
            };
            let _ = join_sect(db, *sid, pid, join_rank);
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
            .get("cultivation")
            .and_then(|s| s.as_map())
            .and_then(|m| m.get("seasons_per_year"))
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

pub(crate) fn detect_blocker(
    session: &SessionState,
    db: &WorldDb,
    player_id: Option<PersonId>,
) -> Option<PendingBlockerDto> {
    // Canonical modal priority SSOT (`IC-W16-M3-INT-01`, `RC16-5B-09`):
    // LifeOver > Perk > WayGlimpse > TribulationReward > Event > Mercy > Auction.
    use crate::actions::guards::{ModalKind, highest_open_modal};
    let modal = |kind: &str, title: &str| PendingBlockerDto {
        kind: kind.to_owned(),
        target_id: session.player_id.clone(),
        title: title.to_owned(),
    };
    if let Some(top) = highest_open_modal(session, db) {
        return Some(match top {
            ModalKind::LifeOver => modal("life_over", "Playthrough ended"),
            ModalKind::Perk => modal("perk", "Pending perk choice"),
            ModalKind::WayGlimpse => modal("way_glimpse", "Pending Dao Way glimpse"),
            ModalKind::TribulationReward => modal("tribulation", "Tribulation reward waiting"),
            ModalKind::Event => modal("event", "Pending event choice"),
            ModalKind::Mercy => modal("mercy", "Pending mercy decision"),
        });
    }
    if player_id
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| !p.alive)
    {
        return Some(modal("life_over", "Playthrough ended"));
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

pub(super) fn news_to_dtos(
    year: i32,
    season: u32,
    news: &[NewsEntry],
    db: &WorldDb,
) -> Vec<NewsRowDto> {
    news.iter()
        .take(24)
        .enumerate()
        .map(|(i, n)| {
            let mut entity_labels = std::collections::BTreeMap::new();
            for eid in &n.entity_ids {
                if let Some(pid) = sim_state::parse_prefixed_id::<sim_core::PersonId>("p", eid)
                    && let Some(p) = db.people.get(pid)
                {
                    entity_labels.insert(eid.clone(), p.name.clone());
                } else if let Some(sn) = crate::views::sect_name(db, Some(eid.as_str())) {
                    entity_labels.insert(eid.clone(), sn);
                } else if let Some(pn) = crate::views::place_name(db, Some(eid.as_str())) {
                    entity_labels.insert(eid.clone(), pn);
                }
            }
            NewsRowDto {
                id: format!("n_{year}_{season}_{i}"),
                year,
                season,
                category: n.category.clone(),
                text_markup: n.text_markup.clone(),
                entity_ids: n.entity_ids.clone(),
                entity_labels,
            }
        })
        .collect()
}

pub(super) fn build_season_audio_cues(
    season: u32,
    year_rolled: bool,
    died: bool,
    blocker: &Option<PendingBlockerDto>,
) -> Vec<AudioCue> {
    // RC16-5B-22 / IC-W16-M1-12: emit strictly canonical `assets/data/audio_config.json` keys.
    let mut cues = vec![AudioCue::SeasonAdvance { season }];
    if year_rolled {
        cues.push(AudioCue::Sfx {
            cue_id: "turn_settle".to_owned(),
        });
    }
    if died {
        cues.push(AudioCue::UiClick {
            cue_id: "alert_warn".to_owned(),
        });
    } else if blocker.is_some() {
        cues.push(AudioCue::UiClick {
            cue_id: "toast_notify".to_owned(),
        });
    }
    cues
}

pub(crate) fn evaluate_observer_auto_pause_readonly(
    db: &WorldDb,
    ap: &sim_state::AutoPauseState,
    prev_event_max: u32,
) -> Vec<sim_api::ObserverPauseEventDto> {
    super::observer_pause::evaluate_observer_auto_pause(db, ap, prev_event_max)
}
