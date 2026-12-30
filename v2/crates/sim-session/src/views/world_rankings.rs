//! Live `T-1` combat power [`RankingsView`] and authoritative [`SectHegemonyDto`] builder
//! split from `views/world.rs` (`<= 780` LOC, `T-082`, `T-075` ascended `hoa_than` exclusion).

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_api::{RankingRowDto, RankingsView, SectHegemonyDto};
use sim_core::{IdKey, PersonId, PlaceId, text_norm};
use sim_data::{GameData, PersonRecord, RatingRecord};
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use super::super::{
    is_place_visible, len_u32, resolve_abs_season, resolve_clock_abs_season,
    resolve_portrait_path_with_data, sect_name,
};

/// Query parameters for [`build_rankings_query`] (`T-082`).
#[derive(Debug, Clone, Default)]
pub struct RankingsQuery<'a> {
    pub realm_filter: Option<i32>,
    pub offset: u32,
    pub limit: u32,
    pub query: Option<&'a str>,
    pub sort_by: Option<&'a str>,
    pub sort_dir: Option<&'a str>,
    pub known_only: bool,
    pub location_filter: Option<&'a str>,
    pub subject_id: Option<&'a str>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum RankingsSort {
    Rating,
    Matches,
    Age,
    Name,
    Realm,
    Delta,
}

fn parse_rankings_sort(
    sort_by: Option<&str>,
    sort_dir: Option<&str>,
) -> (RankingsSort, &'static str, bool) {
    let (key, slug) = match sort_by.map(|s| s.trim().to_ascii_lowercase()).as_deref() {
        Some("matches") => (RankingsSort::Matches, "matches"),
        Some("age") => (RankingsSort::Age, "age"),
        Some("name") => (RankingsSort::Name, "name"),
        Some("realm" | "realm_index") => (RankingsSort::Realm, "realm"),
        Some("delta" | "change") => (RankingsSort::Delta, "delta"),
        _ => (RankingsSort::Rating, "rating"),
    };
    let default_asc = key == RankingsSort::Name;
    let asc = match sort_dir.map(|s| s.trim().to_ascii_lowercase()).as_deref() {
        Some("asc") => true,
        Some("desc") => false,
        _ => default_asc,
    };
    (key, slug, asc)
}

/// Builds `(player_loc, player_sect, known_ids)` for Mortal `known_only` filtering shared
/// between Character Finder and Rankings (`T-082`).
#[must_use]
pub(crate) fn build_known_person_context(
    session: &SessionState,
    db: &WorldDb,
) -> (Option<String>, Option<String>, BTreeSet<String>) {
    let mut known = BTreeSet::new();
    let pid_s = session.player_id.trim();
    if pid_s.is_empty() {
        return (None, None, known);
    }
    known.insert(pid_s.to_owned());
    let mut player_loc = None;
    let mut player_sect = None;
    if let Ok(ppid) = pid_s.parse::<PersonId>() {
        if let Some(pl) = db.people.get(ppid) {
            player_loc = pl.location_id.clone().filter(|s| !s.is_empty());
            player_sect = pl.sect_id.clone().filter(|s| !s.is_empty());
            for v in &pl.met_list {
                if let Some(id) = v
                    .as_str()
                    .or_else(|| v.get("id").and_then(Value::as_str))
                    .or_else(|| v.get("person_id").and_then(Value::as_str))
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                {
                    known.insert(id.to_owned());
                }
            }
        }
        for &tid in db.ties_by_person(ppid) {
            if let Some(tie) = db.ties.get(tid) {
                let other = if tie.a == pid_s { &tie.b } else { &tie.a };
                if !other.is_empty() {
                    known.insert(other.clone());
                }
            }
        }
    }
    for bucket in ["people", "seen", "known"] {
        let Some(val) = session.knowledge.get(bucket) else {
            continue;
        };
        if let Some(obj) = val.as_object() {
            for (k, v) in obj {
                if v == &Value::Bool(false) {
                    continue;
                }
                if let Some(rest) = k.strip_prefix("person:") {
                    known.insert(rest.to_owned());
                } else if k.starts_with('p') && k[1..].bytes().all(|b| b.is_ascii_digit()) {
                    known.insert(k.clone());
                } else if let Some(rest) = k.strip_prefix("cast:") {
                    known.insert(format!("cast:{rest}"));
                }
            }
        } else if let Some(arr) = val.as_array() {
            for item in arr {
                if let Some(k) = item.as_str() {
                    if let Some(rest) = k.strip_prefix("person:") {
                        known.insert(rest.to_owned());
                    } else if k.starts_with('p') && k[1..].bytes().all(|b| b.is_ascii_digit()) {
                        known.insert(k.to_owned());
                    } else if let Some(rest) = k.strip_prefix("cast:") {
                        known.insert(format!("cast:{rest}"));
                    }
                }
            }
        }
    }
    (player_loc, player_sect, known)
}

#[must_use]
pub(crate) fn is_person_known(
    p: &PersonRecord,
    id_str: &str,
    ctx: &(Option<String>, Option<String>, BTreeSet<String>),
    can_see_agency: bool,
) -> bool {
    if p.is_player || p.met_player == Some(true) || can_see_agency || ctx.2.contains(id_str) {
        return true;
    }
    if let Some(ck) = p.cast_key.as_deref().filter(|s| !s.is_empty())
        && ctx.2.contains(&format!("cast:{ck}"))
    {
        return true;
    }
    if ctx.0.is_some() && p.location_id == ctx.0 {
        return true;
    }
    if ctx.1.is_some() && p.sect_id == ctx.1 {
        return true;
    }
    false
}

/// Returns `true` when `p` is an active, living, non-beast, non-ascended cultivator eligible
/// for combat rankings (`T-075` + `T-082`).
#[must_use]
fn is_rankable_cultivator(p: &PersonRecord, rec: &RatingRecord) -> bool {
    if !p.alive || p.is_beast || rec.state.as_deref() == Some("gone") {
        return false;
    }
    p.extras.get("ascended").and_then(Value::as_bool) != Some(true)
}

/// Computes global #1 overall + #1 per realm (`0..=4`) champion counts and rated member counts
/// per sect in a single pass over `db.ratings` (independent of current pagination slice).
fn compute_global_champions_and_sect_counts(
    db: &WorldDb,
) -> (BTreeMap<u32, u32>, BTreeMap<String, u32>) {
    let mut best_overall: Option<(f64, u32, f64, PersonId)> = None;
    let mut best_by_realm: [Option<(f64, u32, f64, PersonId)>; 5] = [None; 5];
    let mut rated_by_sect: BTreeMap<String, u32> = BTreeMap::new();

    for (key, rec) in db.ratings.iter() {
        if key.starts_with('~') {
            continue;
        }
        let Ok(pid) = key.parse::<PersonId>() else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !is_rankable_cultivator(p, rec) {
            continue;
        }
        if let Some(sid) = p.sect_id.as_deref().filter(|s| !s.is_empty()) {
            let slot = rated_by_sect.entry(sid.to_owned()).or_insert(0);
            *slot = slot.saturating_add(1);
        }
        let raw_elo = rec
            .base
            .map(|b| b + rec.offset.unwrap_or(0.0))
            .or(rec.prev)
            .unwrap_or(0.0);
        let matches = rec.n.unwrap_or(0).max(0) as u32;
        let cand = (raw_elo, matches, p.age, pid);
        let better = |cur: Option<(f64, u32, f64, PersonId)>| match cur {
            None => true,
            Some(prev) => cand
                .0
                .total_cmp(&prev.0)
                .then_with(|| cand.1.cmp(&prev.1))
                .then_with(|| cand.2.total_cmp(&prev.2))
                .then_with(|| prev.3.cmp_numeric(cand.3))
                .is_gt(),
        };
        if better(best_overall) {
            best_overall = Some(cand);
        }
        let ri = p.realm_index.clamp(0, 4) as usize;
        if better(best_by_realm[ri]) {
            best_by_realm[ri] = Some(cand);
        }
    }

    let mut counts: BTreeMap<u32, u32> = BTreeMap::new();
    let overall_pid = best_overall.map(|t| t.3);
    if let Some(pid) = overall_pid {
        *counts.entry(pid.get()).or_insert(0) += 1;
    }
    for winner in best_by_realm.into_iter().flatten() {
        if Some(winner.3) != overall_pid {
            *counts.entry(winner.3.get()).or_insert(0) += 1;
        }
    }
    (counts, rated_by_sect)
}

/// Builds full-world authoritative [`SectHegemonyDto`] standings across all active sects
/// (`T-082`, v1 `game_query.gd:15313-15481`), independent of any rankings page slice.
#[must_use]
pub fn build_sect_hegemony(
    db: &WorldDb,
    session: Option<&SessionState>,
    champions: &BTreeMap<u32, u32>,
    rated_by_sect: &BTreeMap<String, u32>,
) -> Vec<SectHegemonyDto> {
    let player_sect_id = session
        .filter(|s| !s.player_id.is_empty())
        .and_then(|s| s.player_id.parse::<PersonId>().ok())
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.sect_id.as_deref())
        .filter(|s| !s.is_empty());

    let abs_season = session.map_or_else(
        || {
            let cy = db
                .world
                .w_clock
                .as_ref()
                .and_then(|c| c.get("year").or_else(|| c.get("kd_year")))
                .and_then(Value::as_i64)
                .map_or(0, |y| y as i32);
            resolve_clock_abs_season(cy, 0, db)
        },
        |s| resolve_abs_season(s, db),
    );

    let mut prov_counts: BTreeMap<String, u32> = BTreeMap::new();
    for (_, prov) in db.provinces.iter() {
        if let Some(owner) = super::world_province::province_owner_sect_id(prov, db) {
            *prov_counts.entry(owner).or_insert(0) += 1;
        }
    }
    let mut place_counts: BTreeMap<String, u32> = BTreeMap::new();
    for (_, pl) in db.places.iter() {
        if let Some(holder) = pl
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            *place_counts.entry(holder.to_owned()).or_insert(0) += 1;
        }
    }
    let mut war_counts: BTreeMap<String, u32> = BTreeMap::new();
    if let Some(wars) = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
    {
        for w in wars {
            let is_active = w
                .get("status")
                .and_then(Value::as_str)
                .is_none_or(|st| st == "active" || st == "ongoing");
            if !is_active {
                continue;
            }
            let Some(a) = w.get("a").and_then(Value::as_str) else {
                continue;
            };
            let Some(d) = w.get("d").and_then(Value::as_str) else {
                continue;
            };
            if crate::host_views::sects_have_active_truce(db, a, d, abs_season) {
                continue;
            }
            *war_counts.entry(a.to_owned()).or_insert(0) += 1;
            *war_counts.entry(d.to_owned()).or_insert(0) += 1;
        }
    }

    let mut champ_by_sect: BTreeMap<String, u32> = BTreeMap::new();
    for (&raw_pid, &cnt) in champions {
        if let Some(pid) = PersonId::from_u32(raw_pid)
            && let Some(sid) = db
                .people
                .get(pid)
                .and_then(|p| p.sect_id.as_deref())
                .filter(|s| !s.is_empty())
        {
            *champ_by_sect.entry(sid.to_owned()).or_insert(0) += cnt;
        }
    }

    let mut rows: Vec<(u8, SectHegemonyDto)> = Vec::new();
    for (sid, s) in db.sects.iter() {
        let status = s
            .status
            .as_deref()
            .or(s.state.as_deref())
            .unwrap_or("active");
        if status == "fallen" || s.fell_year.is_some() {
            continue;
        }
        let kind_s = s.kind.as_deref().unwrap_or("minor");
        let tier_rank: u8 = match kind_s {
            "great" => 2,
            "minor" => 1,
            _ => 0,
        };
        let (power_score, reg_count) =
            sim_story::agency::dynamic_ages::compute_power_score(db, sid);
        let provinces = prov_counts
            .get(&s.id)
            .copied()
            .unwrap_or(0)
            .max(len_u32(reg_count.max(s.regions.len())));
        let places = place_counts.get(&s.id).copied().unwrap_or(0);
        let member_count = len_u32(db.by_sect(sid).len());
        let ranked_count = rated_by_sect.get(&s.id).copied().unwrap_or(0);
        let treasury_lt = db.ledger.balance(&Holder::Sect(sid)).max(0.0);
        let leader_name = s
            .leader_id
            .as_deref()
            .and_then(|lid| lid.parse::<PersonId>().ok())
            .and_then(|pid| db.people.get(pid))
            .map(crate::views::display_person_name);
        let prev_rank = s
            .prev_hegemony_rank
            .or_else(|| s.extras.get("hegemony_rank_prev").and_then(Value::as_i64))
            .filter(|&r| r > 0 && r < 99)
            .map(|r| r as u32);
        let tier = if kind_s == "great" || member_count >= 80 {
            "Great"
        } else if member_count >= 35 {
            "Major"
        } else {
            "Minor"
        };
        rows.push((
            tier_rank,
            SectHegemonyDto {
                sect_id: s.id.clone(),
                name: s.name.clone(),
                rank: 0,
                prev_rank,
                rank_delta: 0,
                sect_kind: kind_s.to_owned(),
                tier: tier.to_owned(),
                provinces,
                places,
                member_count,
                ranked_count,
                power_score: (power_score * 10.0).round() / 10.0,
                treasury_lt: (treasury_lt * 10.0).round() / 10.0,
                champions: champ_by_sect.get(&s.id).copied().unwrap_or(0),
                active_wars: war_counts.get(&s.id).copied().unwrap_or(0),
                leader_id: s.leader_id.clone(),
                leader_name,
                hq_place_id: s.hq_place_id.clone(),
                is_player_sect: player_sect_id == Some(s.id.as_str()),
            },
        ));
    }

    rows.sort_by(|(ta, a), (tb, b)| {
        b.power_score
            .total_cmp(&a.power_score)
            .then_with(|| b.provinces.cmp(&a.provinces))
            .then_with(|| tb.cmp(ta))
            .then_with(|| b.treasury_lt.total_cmp(&a.treasury_lt))
            .then_with(|| a.sect_id.cmp(&b.sect_id))
    });

    rows.into_iter()
        .enumerate()
        .map(|(idx, (_, mut row))| {
            let cur_rank = len_u32(idx + 1);
            row.rank = cur_rank;
            row.rank_delta = row
                .prev_rank
                .map_or(0, |pr| (pr as i32).saturating_sub(cur_rank as i32));
            row
        })
        .collect()
}

/// Builds the live paginated `T-1` combat power [`RankingsView`].
#[must_use]
pub fn build_rankings(
    realm_filter: Option<i32>,
    offset: u32,
    limit: u32,
    db: &WorldDb,
) -> RankingsView {
    build_rankings_with_data(realm_filter, offset, limit, db, None)
}

/// Builds the live paginated `T-1` combat power [`RankingsView`] with `GameData` for accurate
/// portrait resolution (`IC-W16-M1-10`, `RC16-5C-30`).
#[must_use]
pub fn build_rankings_with_data(
    realm_filter: Option<i32>,
    offset: u32,
    limit: u32,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> RankingsView {
    build_rankings_query(
        &RankingsQuery {
            realm_filter,
            offset,
            limit,
            ..RankingsQuery::default()
        },
        None,
        true,
        db,
        gd,
    )
}

/// Builds paginated [`RankingsView`] with server-side `sort_by`/`sort_dir`/`known_only`/
/// `location_filter`/`query`, post-slice DTO materialization, authoritative `subject_rank` +
/// `subject_row` (supporting Jump-to-Me past row 500), and full-world `sect_hegemony` (`T-082`).
#[must_use]
pub fn build_rankings_query(
    params: &RankingsQuery<'_>,
    session: Option<&SessionState>,
    is_observer: bool,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> RankingsView {
    let ratings_season = db
        .ratings
        .get("~season")
        .and_then(|r| r.n)
        .filter(|&n| n > 0)
        .or_else(|| {
            let cy = db
                .world
                .w_clock
                .as_ref()
                .and_then(|c| c.get("year").or_else(|| c.get("kd_year")))
                .and_then(Value::as_i64)
                .map_or(0, |y| y as i32);
            let abs = resolve_clock_abs_season(cy, 0, db);
            (abs > 0).then_some(abs)
        })
        .unwrap_or(0) as i32;

    let folded_query = params
        .query
        .map(|q| text_norm::fold(q.trim()))
        .unwrap_or_default();
    let loc_clean = params
        .location_filter
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let (sort_key, sort_slug, sort_asc) = parse_rankings_sort(params.sort_by, params.sort_dir);
    let mortal_sess = session.filter(|_| !is_observer);
    let abs_season = mortal_sess.map_or(0, |s| resolve_abs_season(s, db));
    let known_ctx = mortal_sess.map(|s| build_known_person_context(s, db));
    let ties_cfg_for_challenge = mortal_sess.map(|_| crate::views::story::ties_config_from_gd(gd));
    let effective_subject = params
        .subject_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            session
                .map(|s| s.player_id.trim())
                .filter(|s| !s.is_empty())
        });

    let to_power = |raw: f64| {
        gd.map_or(raw, |d| {
            sim_rules::cultivation::ladder::rating_power_number(d, raw) as f64
        })
    };

    let (champions, rated_by_sect) = compute_global_champions_and_sect_counts(db);
    let sect_hegemony = build_sect_hegemony(db, session, &champions, &rated_by_sect);
    let challenge_player_realm_ranks = if !is_observer {
        session
            .filter(|s| !s.player_id.trim().is_empty())
            .and_then(|s| s.player_id.parse::<PersonId>().ok())
            .and_then(|pid| db.people.get(pid))
            .map(|p| {
                crate::actions::world_misc::world_misc_rank_challenge::compute_realm_ranks(
                    db,
                    p.realm_index,
                )
            })
    } else {
        None
    };

    struct Candidate<'a> {
        pid: PersonId,
        person: &'a PersonRecord,
        rec: &'a RatingRecord,
        raw_elo: f64,
        rating_power: f64,
        prev_power: Option<f64>,
        delta_power: Option<f64>,
        matches: u32,
        realm_index: i32,
        visible_loc: Option<&'a str>,
        folded_name: Option<String>,
    }

    let mut scored: Vec<Candidate<'_>> = Vec::new();
    for (key, rec) in db.ratings.iter() {
        if key.starts_with('~') {
            continue;
        }
        let Ok(pid) = key.parse::<PersonId>() else {
            continue;
        };
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !is_rankable_cultivator(p, rec) {
            continue;
        }
        let r_idx = p.realm_index as i32;
        if let Some(rf) = params.realm_filter
            && r_idx != rf
        {
            continue;
        }
        let visible_loc = p.location_id.as_deref().filter(|loc| {
            is_observer
                || parse_prefixed_id::<PlaceId>("l", loc)
                    .and_then(|lid| db.places.get(lid))
                    .is_some_and(|pl| is_place_visible(pl, session, db, false))
        });
        if let Some(loc) = loc_clean
            && visible_loc != Some(loc)
        {
            continue;
        }
        if params.known_only
            && let Some(ref kctx) = known_ctx
        {
            let can_see = mortal_sess.is_none_or(|sess| {
                crate::views::map_snapshot::can_see_npc_agency(p, sess, db, gd, abs_season)
            });
            if !is_person_known(p, key, kctx, can_see) {
                continue;
            }
        }
        if !folded_query.is_empty() {
            let name_hit =
                text_norm::fold(&crate::views::display_person_name(p)).contains(&folded_query);
            let id_hit = !name_hit && key.contains(&folded_query);
            let sect_hit = !name_hit
                && !id_hit
                && sect_name(db, p.sect_id.as_deref())
                    .as_deref()
                    .is_some_and(|sn| text_norm::fold(sn).contains(&folded_query));
            if !name_hit && !id_hit && !sect_hit {
                continue;
            }
        }
        let raw_elo = rec
            .base
            .map(|b| b + rec.offset.unwrap_or(0.0))
            .or(rec.prev)
            .unwrap_or(0.0);
        let rating_power = to_power(raw_elo);
        let prev_power = rec.prev.map(to_power);
        let delta_power = prev_power.map(|pr| rating_power - pr);
        let matches = rec.n.unwrap_or(0).max(0) as u32;
        let folded_name = (sort_key == RankingsSort::Name)
            .then(|| text_norm::fold(&crate::views::display_person_name(p)));
        scored.push(Candidate {
            pid,
            person: p,
            rec,
            raw_elo,
            rating_power,
            prev_power,
            delta_power,
            matches,
            realm_index: r_idx,
            visible_loc,
            folded_name,
        });
    }

    scored.sort_by(|a, b| {
        let dir = |ord: std::cmp::Ordering| if sort_asc { ord } else { ord.reverse() };
        let primary = match sort_key {
            RankingsSort::Rating => dir(a.raw_elo.total_cmp(&b.raw_elo))
                .then_with(|| b.matches.cmp(&a.matches))
                .then_with(|| b.person.age.total_cmp(&a.person.age)),
            RankingsSort::Matches => {
                dir(a.matches.cmp(&b.matches)).then_with(|| b.raw_elo.total_cmp(&a.raw_elo))
            }
            RankingsSort::Age => dir(a.person.age.total_cmp(&b.person.age))
                .then_with(|| b.raw_elo.total_cmp(&a.raw_elo)),
            RankingsSort::Name => dir(a
                .folded_name
                .as_deref()
                .unwrap_or("")
                .cmp(b.folded_name.as_deref().unwrap_or(""))),
            RankingsSort::Realm => dir(a.realm_index.cmp(&b.realm_index))
                .then_with(|| dir(a.person.level.cmp(&b.person.level)))
                .then_with(|| b.raw_elo.total_cmp(&a.raw_elo)),
            RankingsSort::Delta => match (a.delta_power, b.delta_power) {
                (Some(da), Some(db_v)) => dir(da.total_cmp(&db_v)),
                (Some(_), None) => std::cmp::Ordering::Less,
                (None, Some(_)) => std::cmp::Ordering::Greater,
                (None, None) => std::cmp::Ordering::Equal,
            }
            .then_with(|| b.raw_elo.total_cmp(&a.raw_elo)),
        };
        primary.then_with(|| a.pid.cmp_numeric(b.pid))
    });

    let materialize = |idx: usize, c: &Candidate<'_>| -> RankingRowDto {
        let p = c.person;
        let base_power = c.rec.base.map(to_power);
        let offset_power = c
            .rec
            .base
            .map(|b| to_power(b + c.rec.offset.unwrap_or(0.0)) - to_power(b));
        let provisional = c.matches < 5 || c.rec.state.as_deref() == Some("provisional");
        let (can_challenge_for_rank, challenge_reason) = if !is_observer
            && let Some(sess) = session
            && !sess.player_id.trim().is_empty()
        {
            match crate::actions::world_misc::world_misc_rank_challenge::evaluate_rank_challenge_eligibility(
                db,
                sess,
                false,
                c.pid,
                abs_season,
                crate::actions::world_misc::world_misc_rank_challenge::RankEligibilityCtx {
                    realm_ranks: challenge_player_realm_ranks.as_ref(),
                    known_ctx: known_ctx.as_ref(),
                    gd,
                    ties_cfg: ties_cfg_for_challenge.as_ref(),
                },
            ) {
                Ok(_) => (Some(true), None),
                Err(code) => (Some(false), Some(code.to_owned())),
            }
        } else {
            (None, None)
        };
        RankingRowDto {
            rank: len_u32(idx + 1),
            person_id: p.id.clone(),
            name: crate::views::display_person_name(p),
            sect_id: p.sect_id.clone(),
            sect_name: sect_name(db, p.sect_id.as_deref()),
            realm_index: c.realm_index,
            level: p.level as i32,
            rating: c.rating_power,
            prev_rating: c.prev_power,
            matches: c.matches,
            age: Some(p.age),
            sex: p.gender.clone(),
            portrait_path: resolve_portrait_path_with_data(p, db, gd),
            base_rating: base_power,
            offset_rating: offset_power,
            provisional: Some(provisional),
            champion_count: Some(champions.get(&c.pid.get()).copied().unwrap_or(0)),
            location_id: c.visible_loc.map(str::to_owned),
            can_challenge_for_rank,
            challenge_reason,
        }
    };

    let (subject_rank, subject_row) = effective_subject
        .and_then(|sid| {
            scored
                .iter()
                .enumerate()
                .find(|(_, c)| c.person.id == sid)
                .map(|(idx, c)| (Some(len_u32(idx + 1)), Some(materialize(idx, c))))
        })
        .unwrap_or((None, None));

    let total = len_u32(scored.len());
    let applied_limit = params.limit.clamp(1, 500);
    // Post-slice DTO materialization: build full RankingRowDto ONLY for the requested page slice.
    let rows = scored
        .iter()
        .enumerate()
        .skip(params.offset as usize)
        .take(applied_limit as usize)
        .map(|(idx, c)| materialize(idx, c))
        .collect();

    RankingsView {
        ratings_season,
        realm_filter: params.realm_filter,
        offset: params.offset,
        limit: applied_limit,
        total,
        rows,
        subject_rank,
        subject_row,
        sect_hegemony: Some(sect_hegemony),
        sort_by: Some(sort_slug.to_owned()),
        sort_dir: Some(if sort_asc { "asc" } else { "desc" }.to_owned()),
    }
}
