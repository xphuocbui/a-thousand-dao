//! Actionable `mission()` contracts, `explore()` leads, first-win-per-Way sparring mastery,
//! and live event-duel replay routing metadata (`T-060`).
//!
//! Execution logic lives in `turn_leads_exec.rs` so every production module stays `<= 780` LOC.

#[path = "turn_leads_exec.rs"]
pub(crate) mod exec;
#[path = "turn_leads_validate.rs"]
pub(crate) mod validate;
pub(crate) use exec::{exec_explore_lead_verb, exec_mission_contract_verb};
use validate::find_local_adversaries;
pub(crate) use validate::{
    is_guarded_cache_on_cooldown, validate_explore_target, validate_mission_target,
};

use serde_json::{Value, json};
use sim_api::{EventDuelReplayMetaDto, ExploreLeadDto, MissionContractDto};
use sim_core::{ItemId, PersonId, PlaceId};
use sim_data::{GameData, PersonRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_world::memories::record_memory;

/// Persisted `PersonRecord::extras` key tracking claimed first-win-per-Way sparring mastery IDs.
pub const EXTRA_SPAR_WAY_MASTERY_WINS: &str = "spar_way_mastery_wins";
/// Persisted `PersonRecord::extras` key tracking per-place `guarded_cache` next-eligible abs seasons (`RC-W6AR2-05`).
pub const EXTRA_GUARDED_CACHE_COOLDOWNS: &str = "guarded_cache_cooldowns";
/// Seasonal cooldown applied to a place after claiming its `guarded_cache` (`RC-W6AR2-05`).
pub(crate) const GUARDED_CACHE_COOLDOWN_SEASONS: i64 = 4;
/// Maximum Dao tree points granted across a lifetime from first-win-per-Way sparring mastery.
const MAX_WAY_SPAR_MASTERY_POINTS: usize = 12;
/// Key under `session.pending_meta` storing the latest live duel replay routing metadata (`T-060`).
const PENDING_META_LAST_DUEL_KEY: &str = "last_event_duel_replay";

/// Summary receipt returned by actionable `mission()` / `explore()` execution (`T-060`).
#[derive(Debug, Default, Clone)]
pub(crate) struct TurnVerbLeadReceipt {
    pub fight_id: Option<String>,
    pub way_mastery_way_id: Option<String>,
    pub selected_target_id: Option<String>,
}

/// Persists live duel replay routing metadata on `session.pending_meta` (`T-060`).
pub(crate) fn record_last_event_duel_replay(
    session: &mut SessionState,
    meta: &EventDuelReplayMetaDto,
) {
    let val = serde_json::to_value(meta).unwrap_or(Value::Null);
    if !session.pending_meta.is_object() {
        session.pending_meta = json!({});
    }
    if let Some(obj) = session.pending_meta.as_object_mut() {
        obj.insert(PENDING_META_LAST_DUEL_KEY.to_owned(), val);
    }
}

/// Reads the latest live duel replay routing metadata from `session.pending_meta` (`T-060`).
#[must_use]
pub(crate) fn read_last_event_duel_replay(
    session: &SessionState,
) -> Option<EventDuelReplayMetaDto> {
    let raw = session.pending_meta.get(PENDING_META_LAST_DUEL_KEY)?;
    serde_json::from_value::<EventDuelReplayMetaDto>(raw.clone()).ok()
}

/// Builds an [`EventDuelReplayMetaDto`] from a settled duel and records it on `session.pending_meta`.
pub(crate) fn make_and_record_duel_meta(
    db: &WorldDb,
    session: &mut SessionState,
    fight_id: &str,
    opponent_pid: PersonId,
    player_won: bool,
    duration_ms: i32,
    source: &str,
) -> EventDuelReplayMetaDto {
    let opponent_name = db.people.get(opponent_pid).map_or_else(
        || opponent_pid.to_string(),
        crate::views::display_person_name,
    );
    let meta = EventDuelReplayMetaDto {
        fight_id: fight_id.to_owned(),
        opponent_id: opponent_pid.to_string(),
        opponent_name,
        player_won,
        duration_ms,
        source: source.to_owned(),
    };
    record_last_event_duel_replay(session, &meta);
    meta
}

/// Stamps `fight_id` + `has_replay: true` onto a pending mercy or event-data JSON object (`T-060`).
pub(crate) fn stamp_replay_fields(val: &mut Value, key: &str, fight_id: &str) {
    if let Some(obj) = val.as_object_mut() {
        obj.insert(key.to_owned(), Value::String(fight_id.to_owned()));
        obj.insert("has_replay".to_owned(), Value::Bool(true));
    }
}

/// Reads the sorted list of Way IDs already mastered via first-win sparring on `player`.
#[must_use]
pub(crate) fn claimed_spar_way_masteries(player: &PersonRecord) -> Vec<String> {
    player
        .extras
        .get(EXTRA_SPAR_WAY_MASTERY_WINS)
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

/// Resolves an NPC's primary Dao Way `(way_id, display_name)` deterministically.
#[must_use]
pub(crate) fn primary_way_of_person(
    p: &PersonRecord,
    gd: Option<&GameData>,
) -> Option<(String, String)> {
    let mut best: Option<(usize, String)> = None;
    if let Some(Value::Object(map)) = p.way_nodes_open.as_ref() {
        for (wid, val) in map {
            let cnt = val
                .as_array()
                .map_or(0, Vec::len)
                .max(usize::from(val.as_bool() == Some(true)));
            if cnt == 0 || wid.trim().is_empty() {
                continue;
            }
            let replace = match &best {
                None => true,
                Some((bc, bw)) => cnt > *bc || (cnt == *bc && wid < bw),
            };
            if replace {
                best = Some((cnt, wid.clone()));
            }
        }
    }
    if let Some((_, wid)) = best {
        return Some((wid.clone(), resolve_way_name(&wid, gd)));
    }
    let data = gd?;
    if data.dao_ways.is_empty() {
        return None;
    }
    let mut keys: Vec<&str> = data.dao_ways.iter().map(|(_, k, _)| k).collect();
    keys.sort();
    let idx = (sim_core::fnv1a_64_str(&p.id) as usize) % keys.len();
    let wid = keys[idx].to_owned();
    Some((wid.clone(), resolve_way_name(&wid, Some(data))))
}

fn resolve_way_name(way_id: &str, gd: Option<&GameData>) -> String {
    gd.and_then(|d| d.dao_ways.get_by_key(way_id))
        .map(|w| {
            if !w.title.trim().is_empty() {
                w.title.as_str()
            } else {
                w.name.as_str()
            }
        })
        .filter(|s| !s.trim().is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| crate::views::humanize_stat_or_art_label(way_id))
}

/// Extracts up to 4 readable kit preview tags (weapon/armor, main technique, style) for an NPC.
#[must_use]
pub(crate) fn extract_adversary_kit(
    p: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Vec<String> {
    let mut kit = Vec::with_capacity(4);
    for (slot, raw) in crate::views::equipped_slot_map(p).iter() {
        if kit.len() >= 2 {
            break;
        }
        if matches!(slot.as_str(), "weapon" | "armor" | "relic_0")
            && let Some(iid) = parse_prefixed_id::<ItemId>("i", raw)
            && let Some(it) = db.items.get(iid)
            && let Some(name) = it.name.as_deref().filter(|s| !s.trim().is_empty())
        {
            kit.push(name.to_owned());
        }
    }
    for tid in p.techniques.keys() {
        if kit.len() >= 4 {
            break;
        }
        let tid = tid.trim();
        if tid.is_empty() {
            continue;
        }
        let label = gd
            .and_then(|d| {
                d.items_cong_phap
                    .templates
                    .get_by_key(tid)
                    .map(|t| t.name.as_str())
                    .or_else(|| d.combat_arts.get_by_key(tid).map(|a| a.name.as_str()))
            })
            .filter(|s| !s.trim().is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| crate::views::humanize_stat_or_art_label(tid));
        if !kit.contains(&label) {
            kit.push(label);
        }
    }
    if kit.is_empty() {
        if let Some((_, wname)) = primary_way_of_person(p, gd) {
            kit.push(wname);
        } else {
            kit.push(format!("Realm {} Cultivator", p.realm_index.clamp(0, 4)));
        }
    }
    kit.truncate(4);
    kit
}

/// Grants first-win-per-Way sparring mastery on the player's first win against `opp_pid`'s Way (`T-060`).
pub(crate) fn award_first_win_way_mastery(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_pid: PersonId,
    opp_pid: PersonId,
    year: i32,
    season: u32,
) -> Option<(String, String)> {
    let opp = db.people.get(opp_pid)?;
    let (way_id, way_name) = primary_way_of_person(opp, gd)?;
    let mut claimed = db
        .people
        .get(player_pid)
        .map(claimed_spar_way_masteries)
        .unwrap_or_default();
    if claimed.iter().any(|w| w == &way_id) {
        return None;
    }
    claimed.push(way_id.clone());
    claimed.sort();
    claimed.dedup();
    let grant_tree_pt = claimed.len() <= MAX_WAY_SPAR_MASTERY_POINTS;
    if let Some(p) = db.people.get_mut(player_pid) {
        p.extras
            .insert(EXTRA_SPAR_WAY_MASTERY_WINS.to_owned(), json!(claimed));
        if grant_tree_pt {
            p.tree_points = Some(p.tree_points.unwrap_or(0).saturating_add(1));
        }
        let insight = 12.0 * (1.0 + p.realm_index.max(0) as f64);
        if let Some(data) = gd {
            let step = sim_rules::cultivation::rules::tu_vi_step_plan(p, data, insight);
            p.level = step.level;
            p.stage = step.stage;
            p.tu_vi = step.tu_vi;
            p.level_peak = p.level_peak.max(step.level);
            if step.tree_points_gained > 0 {
                p.tree_points = Some(
                    p.tree_points
                        .unwrap_or(0)
                        .saturating_add(step.tree_points_gained),
                );
            }
        } else {
            p.tu_vi += insight;
        }
    }
    record_memory(
        db,
        player_pid,
        json!({
            "yr": year,
            "s": season,
            "kind": "way_spar_mastery",
            "way_id": way_id,
            "other_id": opp_pid.to_string(),
        }),
    );
    Some((way_id, way_name))
}

fn mission_site_context(db: &WorldDb, player: &PersonRecord) -> Option<(String, bool, f64)> {
    let loc = player.location_id.as_deref().unwrap_or("").trim();
    if loc.is_empty() {
        return None;
    }
    let pl_opt = parse_prefixed_id::<PlaceId>("l", loc).and_then(|lid| db.places.get(lid));
    let has_bounty = pl_opt.is_some_and(|pl| pl.bounties == Some(true));
    let active_sect = player.parsed_sect_id().and_then(|sid| {
        db.sects
            .get(sid)
            .filter(|s| s.status.as_deref() == Some("active"))
            .map(|_| sid)
    });
    let pid = player.id.parse::<PersonId>().ok()?;
    let at_sect_site = active_sect.is_some_and(|sid| {
        sim_world::sects::members::is_at_sect_seat_or_hall(db, sid, loc)
            && db
                .standing
                .get(&sim_world::sects::members::standing_key(sid, pid))
                .is_none_or(|st| st.standing >= -10.0)
    });
    if !at_sect_site && !has_bounty {
        return None;
    }
    let scales = [1.0, 8.0, 60.0, 400.0, 3_000.0];
    let r_idx = (player.realm_index.max(0) as usize).min(4);
    let base = if at_sect_site { 10.0 } else { 8.0 } * scales[r_idx];
    Some((loc.to_owned(), at_sect_site, base))
}

struct OppPreview {
    id: Option<String>,
    name: Option<String>,
    realm: Option<i32>,
    kit: Vec<String>,
    way_id: Option<String>,
    way_name: Option<String>,
    first_win: bool,
}

fn preview_opp(
    opp: Option<&PersonRecord>,
    db: &WorldDb,
    gd: Option<&GameData>,
    claimed: &[String],
) -> OppPreview {
    let way = opp.and_then(|o| primary_way_of_person(o, gd));
    let first_win = claimed.len() < MAX_WAY_SPAR_MASTERY_POINTS
        && way
            .as_ref()
            .is_some_and(|(wid, _)| !claimed.iter().any(|c| c == wid));
    OppPreview {
        id: opp.map(|o| o.id.clone()),
        name: opp.map(crate::views::display_person_name),
        realm: opp.map(|o| o.realm_index as i32),
        kit: opp.map_or_else(Vec::new, |o| extract_adversary_kit(o, db, gd)),
        way_id: way.as_ref().map(|(id, _)| id.clone()),
        way_name: way.as_ref().map(|(_, n)| n.clone()),
        first_win,
    }
}

/// Deterministically builds 1–3 selectable local mission contracts with adversary kit & reward preview (`T-060`).
#[must_use]
pub(crate) fn build_local_mission_contracts(
    db: &WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    year: i32,
    season: u32,
) -> Vec<MissionContractDto> {
    build_local_mission_contracts_inner(db, gd, pid, year, season, false)
}

#[must_use]
pub(crate) fn build_local_mission_contracts_inner(
    db: &WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    year: i32,
    season: u32,
    ignore_cap: bool,
) -> Vec<MissionContractDto> {
    let Some(player) = db.people.get(pid).filter(|p| p.alive) else {
        return Vec::new();
    };
    if !ignore_cap {
        let max_per_year = gd
            .and_then(|d| {
                d.session_actions
                    .sections
                    .get("mission")?
                    .get("max_per_year")?
                    .as_i64()
            })
            .unwrap_or(4)
            .max(1);
        let m_yr = player
            .extras
            .get("mission_year")
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        let m_cnt = player
            .extras
            .get("mission_count_year")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        if m_yr == i64::from(year) && m_cnt >= max_per_year {
            return Vec::new();
        }
    }
    let Some((loc, is_sect, base_lt)) = mission_site_context(db, player) else {
        return Vec::new();
    };
    let abs_s = i64::from(year) * 4 + i64::from(season);
    let claimed = claimed_spar_way_masteries(player);
    let reg_id = parse_prefixed_id::<PlaceId>("l", &loc)
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.region_id.as_deref());
    let spar_peers = find_local_adversaries(db, pid, player, &loc, reg_id, false, 2);
    let hostile_peers = find_local_adversaries(db, pid, player, &loc, reg_id, true, 2);
    let r_idx = player.realm_index.clamp(0, 4) as f64;
    let base_st = if is_sect { 2.0 } else { 0.0 };
    let base_ct = if is_sect { 10.0 + r_idx * 5.0 } else { 0.0 };
    let base_risk = gd
        .and_then(|d| {
            d.session_actions
                .sections
                .get("mission")?
                .get("injury_chance")?
                .as_f64()
        })
        .unwrap_or(0.10)
        * 100.0;

    let spar_p = preview_opp(
        spar_peers.first().and_then(|&id| db.people.get(id)),
        db,
        gd,
        &claimed,
    );
    let hunt_p = preview_opp(
        hostile_peers.first().and_then(|&id| db.people.get(id)),
        db,
        gd,
        &claimed,
    );
    let mut out = vec![MissionContractDto {
        contract_id: format!("contract:{loc}:{abs_s}:0"),
        kind: if is_sect {
            "sect_escort"
        } else {
            "patrol_bounty"
        }
        .to_owned(),
        title: if is_sect {
            "Sect Perimeter Escort"
        } else {
            "Local Road Patrol"
        }
        .to_owned(),
        summary: "Steady commission with predictable payout and reduced injury risk.".to_owned(),
        is_sect_contract: is_sect,
        reward_lt: (base_lt * 10.0).round() / 10.0,
        standing_gain: base_st,
        contrib_gain: base_ct,
        injury_risk_pct: (base_risk * 0.7).clamp(0.0, 100.0),
        adversary_id: None,
        adversary_name: None,
        adversary_realm_index: None,
        adversary_kit: Vec::new(),
        adversary_way_id: None,
        adversary_way_name: None,
        first_win_way_mastery_bonus: false,
    }];
    if spar_p.id.is_some() {
        out.push(MissionContractDto {
            contract_id: format!("contract:{loc}:{abs_s}:1"),
            kind: "way_spar".to_owned(),
            title: spar_p.name.as_deref().map_or_else(
                || "Martial Hall Sparring Bout".to_owned(),
                |n| format!("Sparring Contract: {n}"),
            ),
            summary: if spar_p.first_win {
                "Live sparring bout — first victory against this Dao Way grants lasting Way mastery."
            } else {
                "Live sparring bout testing your formation against a peer cultivator."
            }
            .to_owned(),
            is_sect_contract: is_sect,
            reward_lt: (base_lt * 1.20 * 10.0).round() / 10.0,
            standing_gain: if is_sect { base_st + 1.0 } else { 0.0 },
            contrib_gain: if is_sect { base_ct * 1.2 } else { 0.0 },
            injury_risk_pct: 0.0,
            adversary_id: spar_p.id,
            adversary_name: spar_p.name,
            adversary_realm_index: spar_p.realm,
            adversary_kit: spar_p.kit,
            adversary_way_id: spar_p.way_id,
            adversary_way_name: spar_p.way_name,
            first_win_way_mastery_bonus: spar_p.first_win,
        });
    }
    if hunt_p.id.is_some() {
        out.push(MissionContractDto {
            contract_id: format!("contract:{loc}:{abs_s}:2"),
            kind: "rogue_hunt".to_owned(),
            title: hunt_p.name.as_deref().map_or_else(
                || "High-Risk Suppression Bounty".to_owned(),
                |n| format!("Suppress Rogue: {n}"),
            ),
            summary: "Live duel contract with boosted payout and contribution on victory."
                .to_owned(),
            is_sect_contract: is_sect,
            reward_lt: (base_lt * 1.45 * 10.0).round() / 10.0,
            standing_gain: if is_sect { base_st + 2.0 } else { 0.0 },
            contrib_gain: if is_sect { base_ct * 1.5 } else { 0.0 },
            injury_risk_pct: (base_risk * 1.6).clamp(0.0, 100.0),
            adversary_id: hunt_p.id,
            adversary_name: hunt_p.name,
            adversary_realm_index: hunt_p.realm,
            adversary_kit: hunt_p.kit,
            adversary_way_id: hunt_p.way_id,
            adversary_way_name: hunt_p.way_name,
            first_win_way_mastery_bonus: hunt_p.first_win,
        });
    }
    out
}

/// Deterministically builds 1–3 selectable local exploration leads with guarded loot & adversary preview (`T-060`).
#[must_use]
pub(crate) fn build_local_explore_leads(
    db: &WorldDb,
    gd: Option<&GameData>,
    pid: PersonId,
    year: i32,
    season: u32,
) -> Vec<ExploreLeadDto> {
    let Some(player) = db.people.get(pid).filter(|p| p.alive) else {
        return Vec::new();
    };
    let loc = player.location_id.as_deref().unwrap_or("").trim();
    let Some(lid) = parse_prefixed_id::<PlaceId>("l", loc) else {
        return Vec::new();
    };
    let Some(pl) = db.places.get(lid) else {
        return Vec::new();
    };
    let abs_s = i64::from(year) * 4 + i64::from(season);
    let claimed = claimed_spar_way_masteries(player);
    let spar_peers =
        find_local_adversaries(db, pid, player, loc, pl.region_id.as_deref(), false, 2);
    let hostile_peers =
        find_local_adversaries(db, pid, player, loc, pl.region_id.as_deref(), true, 2);
    let scales: [f64; 5] = [1.0, 6.0, 40.0, 260.0, 1_800.0];
    let r_idx = (player.realm_index.max(0) as usize).min(4);
    let cache_est = 16.0 * scales[r_idx];

    let lure_name = db.items.iter().find_map(|(_, it)| {
        (it.lost == Some(true)
            && it.extras.get("place_id").and_then(Value::as_str) == Some(loc)
            && it.extras.get("relic_lure").and_then(Value::as_bool) == Some(true))
        .then(|| it.name.clone().unwrap_or_else(|| it.id.clone()))
    });
    let has_hidden = db.world.w_world_ledgers.as_ref().is_some_and(|l| {
        ["hidden_slots", "tile_secrets"].iter().any(|b| {
            l.get(*b).and_then(Value::as_array).is_some_and(|arr| {
                arr.iter().any(|e| {
                    e.get("discovered").and_then(Value::as_bool) != Some(true)
                        && e.get("place_id").and_then(Value::as_str) == Some(loc)
                })
            })
        })
    });
    let herb_preview = pl
        .herb_site
        .as_ref()
        .and_then(|hs| hs.main_herb.clone())
        .or_else(|| {
            pl.herb_grounds
                .as_ref()
                .and_then(|g| g.first())
                .map(|g| g.herb.clone())
        })
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "Spirit Herbs".to_owned());
    let (l0_kind, l0_title, l0_summary, l0_reward, l0_est) = if let Some(rn) = lure_name {
        (
            "relic_lure",
            format!("Claim Relic Aura: {rn}"),
            "Follow the shimmering relic aura reported at this site.".to_owned(),
            rn,
            cache_est * 2.0,
        )
    } else if has_hidden {
        (
            "hidden_trace",
            "Survey Concealed Traces".to_owned(),
            "Focus your Divine Sense on concealed formations and hidden traces nearby.".to_owned(),
            "Hidden Site Clue & Discovery".to_owned(),
            cache_est * 0.75,
        )
    } else {
        let lbl = crate::views::humanize_stat_or_art_label(&herb_preview);
        (
            "herb_vein",
            format!("Forage {lbl} Vein"),
            "Sweep the local spirit-herb terraces for mature stalks.".to_owned(),
            format!("1-3x {lbl}"),
            (12.0 * scales[r_idx]).round(),
        )
    };
    let guard_p = preview_opp(
        hostile_peers.first().and_then(|&id| db.people.get(id)),
        db,
        gd,
        &claimed,
    );
    let has_ruin = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("ruins"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|r| {
                if r.get("place_id").and_then(Value::as_str) != Some(loc) {
                    return false;
                }
                let last_delve = r
                    .get("last_delve_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(-999_999);
                if last_delve >= abs_s {
                    return false;
                }
                let elig = r
                    .get("salvage_eligible")
                    .and_then(Value::as_bool)
                    .unwrap_or(true);
                let raw_st = r.get("stash_acct").and_then(Value::as_str).unwrap_or("");
                let st_k = raw_st.strip_prefix("stash:").unwrap_or(raw_st);
                let stash_avail = if st_k.is_empty() {
                    0.0
                } else {
                    db.ledger
                        .balance(&sim_state::Holder::Stash(sim_state::MarketKey(
                            st_k.to_owned(),
                        )))
                        .max(0.0)
                };
                elig || stash_avail > 1e-6
            })
        });

    let mut out = vec![ExploreLeadDto {
        lead_id: format!("lead:{loc}:{abs_s}:0"),
        place_id: loc.to_owned(),
        kind: l0_kind.to_owned(),
        title: l0_title,
        summary: l0_summary,
        guarded: false,
        reward_preview: l0_reward,
        reward_lt_est: l0_est,
        adversary_id: None,
        adversary_name: None,
        adversary_realm_index: None,
        adversary_kit: Vec::new(),
        adversary_way_id: None,
        adversary_way_name: None,
        first_win_way_mastery_bonus: false,
    }];
    if guard_p.id.is_some() && !is_guarded_cache_on_cooldown(player, loc, abs_s) {
        out.push(ExploreLeadDto {
            lead_id: format!("lead:{loc}:{abs_s}:1"),
            place_id: loc.to_owned(),
            kind: "guarded_cache".to_owned(),
            title: guard_p.name.as_deref().map_or_else(
                || "Guarded Spirit Cache".to_owned(),
                |n| format!("Guarded Cache ({n})"),
            ),
            summary:
                "Contest a guarded cache in a live fight to claim aged herbs and salvaged stones."
                    .to_owned(),
            guarded: true,
            reward_preview: format!("Rare Herb Cache + ~{:.0} LT salvage", cache_est),
            reward_lt_est: cache_est,
            adversary_id: guard_p.id,
            adversary_name: guard_p.name,
            adversary_realm_index: guard_p.realm,
            adversary_kit: guard_p.kit,
            adversary_way_id: guard_p.way_id,
            adversary_way_name: guard_p.way_name,
            first_win_way_mastery_bonus: guard_p.first_win,
        });
    }
    if has_ruin {
        out.push(ExploreLeadDto {
            lead_id: format!("lead:{loc}:{abs_s}:2"),
            place_id: loc.to_owned(),
            kind: "ruin_delve".to_owned(),
            title: "Delve Ancient Ruin".to_owned(),
            summary: "Salvage lingering spirit stones and remnants from a fallen ruin here."
                .to_owned(),
            guarded: false,
            reward_preview: format!("Ruin Salvage (~{:.0} LT)", cache_est * 1.5),
            reward_lt_est: cache_est * 1.5,
            adversary_id: None,
            adversary_name: None,
            adversary_realm_index: None,
            adversary_kit: Vec::new(),
            adversary_way_id: None,
            adversary_way_name: None,
            first_win_way_mastery_bonus: false,
        });
    } else {
        let trial_p = preview_opp(
            spar_peers.first().and_then(|&id| db.people.get(id)),
            db,
            gd,
            &claimed,
        );
        if trial_p.id.is_some() {
            out.push(ExploreLeadDto {
                lead_id: format!("lead:{loc}:{abs_s}:2"),
                place_id: loc.to_owned(),
                kind: "way_spar_trial".to_owned(),
                title: trial_p.name.as_deref().map_or_else(
                    || "Field Sparring Exchange".to_owned(),
                    |n| format!("Way Exchange: {n}"),
                ),
                summary: if trial_p.first_win {
                    "Exchange pointers in a live spar — first win against this Way grants Dao mastery."
                } else {
                    "Exchange martial pointers in a live friendly spar to hone your technique."
                }
                .to_owned(),
                guarded: true,
                reward_preview: if trial_p.first_win {
                    "First-Win Way Mastery + Insight"
                } else {
                    "Martial Practice (Way Mastered)"
                }
                .to_owned(),
                reward_lt_est: 0.0,
                adversary_id: trial_p.id,
                adversary_name: trial_p.name,
                adversary_realm_index: trial_p.realm,
                adversary_kit: trial_p.kit,
                adversary_way_id: trial_p.way_id,
                adversary_way_name: trial_p.way_name,
                first_win_way_mastery_bonus: trial_p.first_win,
            });
        }
    }
    out
}
