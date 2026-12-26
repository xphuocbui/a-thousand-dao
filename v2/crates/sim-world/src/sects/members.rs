//! Sect membership, standing (F10), ranks, and player/NPC sect action helpers.
//!
//! Covers: join (HQ + branch halls `IC-M2-07`), leave, promote, atone expulsion,
//! buy item, learn manual, lever, adopt disciple, and dispatch disciple errand.

#[path = "members_ops.rs"]
mod members_ops;

use self::members_ops::atonement_terms_from_cfg;
pub use self::members_ops::{
    LearnManualReq, MembersConfig, PavilionManualTerms, PromotionStep, buy_sect_item,
    disciple_errand_params, dispatch_disciple_errand, init_members_config_from_gd,
    learn_sect_manual, learn_sect_manual_checked, members_config_for, pavilion_manual_terms,
    promotion_step_from_gd, sect_archetype_from_gd, sect_cong_phap_pool, sect_teaching_entries,
    teaching_contrib_cost,
};

use serde_json::{Map, Value};
use sim_core::{PersonId, PlaceId, SectId, SimError, SimResult};
use sim_data::{GameData, SectRecord, StandingRecord};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use crate::demographics::{admits_core, admits_outer, is_no_lean};
use crate::sects::succession::canonical_ladder_rank;
use crate::ties::add_pinned;

const ALLOWED_DIALS: [&str; 5] = [
    "tax",
    "expansion",
    "openness",
    "war_readiness",
    "recruitment",
];

fn current_abs_season(db: &WorldDb) -> (i32, u32, i64) {
    let (yr, sn) = db
        .world
        .w_clock
        .as_ref()
        .map(|c| {
            (
                c.get("year").and_then(Value::as_i64).unwrap_or(0) as i32,
                c.get("season_i").and_then(Value::as_i64).unwrap_or(0) as u32,
            )
        })
        .unwrap_or((0, 0));
    (yr, sn, i64::from(yr) * 4 + i64::from(sn))
}

/// Data-driven recruit standing threshold (`RC6-03-P2-25`, `sect_members.gd:641`).
fn recruit_line_of(mcfg: &MembersConfig, db: &WorldDb, sect_id: SectId) -> f64 {
    let rec_dial = db
        .sects
        .get(sect_id)
        .map(|s| {
            s.dials
                .as_ref()
                .and_then(|d| d.get("recruitment"))
                .and_then(Value::as_f64)
                .unwrap_or_else(|| {
                    let arch = s
                        .extras
                        .get("archetype")
                        .and_then(Value::as_str)
                        .or_else(|| s.doctrine.as_ref().and_then(Value::as_str))
                        .or_else(|| {
                            (!s.key.is_empty())
                                .then(|| {
                                    mcfg.sect_archetypes.get(s.key.as_str()).map(String::as_str)
                                })
                                .flatten()
                        })
                        .unwrap_or("");
                    mcfg.archetype_recruit_dial
                        .get(arch)
                        .copied()
                        .unwrap_or(2.0)
                })
        })
        .unwrap_or(2.0);
    mcfg.recruit_line_base - mcfg.recruit_line_per_dial * rec_dial
}

/// Returns `true` iff `loc` is the seat (`hq_place_id`) or a branch hall (`hall_of == sect.key`
/// or `kind == "sect_hall" && holder == sect_id`) of `sect_id` (`IC-W14-M2-04`, `RC3B-P2-13`).
#[must_use]
pub fn is_at_sect_seat_or_hall(db: &WorldDb, sect_id: SectId, loc: &str) -> bool {
    let Some(sect) = db.sects.get(sect_id) else {
        return false;
    };
    place_accepts_sect_join(db, sect_id, sect, loc.trim())
}

fn place_accepts_sect_join(db: &WorldDb, sect_id: SectId, sect: &SectRecord, loc: &str) -> bool {
    if loc.is_empty() {
        return false;
    }
    if sect.hq_place_id.as_deref() == Some(loc) {
        return true;
    }
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", loc) else {
        return false;
    };
    let Some(place) = db.places.get(pl_id) else {
        return false;
    };
    // Accept branch halls (`IC-M2-07` / `RC6-03-P1-23`): `hall_of == sect.key` or `sect_hall && holder == sect.id`.
    if !sect.key.is_empty()
        && place.hall_of.as_ref().and_then(Value::as_str) == Some(sect.key.as_str())
    {
        return true;
    }
    let sid_s = sect_id.to_string();
    place.kind.as_deref() == Some("sect_hall")
        && place.holder.as_ref().and_then(Value::as_str) == Some(sid_s.as_str())
}

/// Checked rank ordering returning `None` for unknown rank slugs (`RC03-P1-26`).
#[must_use]
pub fn rank_order_opt(rank: &str) -> Option<u8> {
    match rank {
        "tap_dich" => Some(0),
        "ngoai_mon" => Some(1),
        "noi_mon" => Some(2),
        "chap_su" => Some(3),
        "chan_truyen" => Some(4),
        "khach_khanh" => Some(5),
        "truong_lao" => Some(6),
        "thai_thuong" => Some(7),
        "retired_head" => Some(8),
        "tong_chu" => Some(9),
        _ => None,
    }
}

/// Canonical rank ordering from servitor (`0`) to sect head (`9`).
#[must_use]
pub fn rank_order(rank: &str) -> u8 {
    rank_order_opt(rank).unwrap_or(1)
}

/// Canonical standing record key (`"s1:p42"`).
#[must_use]
pub fn standing_key(sect_id: SectId, person_id: PersonId) -> String {
    format!("{sect_id}:{person_id}")
}

/// Outcome of a sect member action.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SectActionResult {
    pub ok: bool,
    pub code: String,
    pub detail: String,
}

impl SectActionResult {
    pub(crate) fn ok(detail: impl Into<String>) -> Self {
        Self {
            ok: true,
            code: String::new(),
            detail: detail.into(),
        }
    }

    pub(crate) fn err(code: impl Into<String>, detail: impl Into<String>) -> Self {
        Self {
            ok: false,
            code: code.into(),
            detail: detail.into(),
        }
    }
}

/// Synchronizes `sect_id`, `sect_rank`, and `last_sect_id` / `last_sect_rank` on `person_id`.
pub fn sync_rank_transition(
    db: &mut WorldDb,
    person_id: PersonId,
    new_sect: Option<SectId>,
    new_rank: Option<&str>,
) -> SimResult<()> {
    if let Some(p) = db.people.get_mut(person_id) {
        let old_sect = p.sect_id.clone();
        let old_rank = p.sect_rank.clone();
        if old_sect.is_some() && old_sect != new_sect.map(|s| s.to_string()) {
            p.last_sect_id = old_sect;
            p.last_sect_rank = old_rank;
        }
        p.sect_rank = new_rank.map(str::to_owned);
        p.authored_rank = None;
        if new_sect.is_some() {
            p.ever_joined_sect = Some(true);
        }
    }
    db.set_person_sect(person_id, new_sect)?;
    Ok(())
}

/// Formula F10 standing update (gains smoothed by `1 - St/100` when `St >= 0`; losses applied in full).
pub fn change_standing(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    delta: f64,
    contribution_delta: f64,
) -> f64 {
    let key = standing_key(sect_id, person_id);
    let mut rec = db.standing.get(&key).cloned().unwrap_or(StandingRecord {
        id: key.clone(),
        sect: sect_id.to_string(),
        person: person_id.to_string(),
        standing: 0.0,
        contribution: 0.0,
        extras: Default::default(),
    });
    let eff = if delta > 0.0 && rec.standing >= 0.0 {
        delta * (1.0 - rec.standing / 100.0).max(0.0)
    } else {
        delta
    };
    rec.standing = (rec.standing + eff).clamp(-100.0, 100.0);
    rec.contribution = (rec.contribution + contribution_delta).max(0.0);
    if rec.standing < -25.0 {
        rec.extras
            .insert("enforcement_warning".to_owned(), Value::Bool(true));
    } else {
        rec.extras.shift_remove("enforcement_warning");
    }
    let out = rec.standing;
    db.standing.insert(key, rec);
    out
}

/// Joins `person_id` to `sect_id` at `join_rank` (`"ngoai_mon"` default) using cached config.
pub fn join_sect(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    join_rank: &str,
) -> SimResult<SectActionResult> {
    let mcfg = members_config_for(None);
    join_sect_with_cfg(db, &mcfg, sect_id, person_id, join_rank)
}

/// Joins `person_id` to `sect_id` with an explicit [`MembersConfig`], accepting HQ and branch halls
/// (`IC-M2-07` / `RC6-03-P1-23`) and blocking sect switching, empty player location, and under-floor
/// realms (`RC6-03-P2-25`).
pub fn join_sect_with_cfg(
    db: &mut WorldDb,
    mcfg: &MembersConfig,
    sect_id: SectId,
    person_id: PersonId,
    join_rank: &str,
) -> SimResult<SectActionResult> {
    let Some(p_snap) = db.people.get(person_id) else {
        return Ok(SectActionResult::err(
            "invalid_member",
            "must be a living cultivator",
        ));
    };
    if !p_snap.alive || p_snap.is_beast {
        return Ok(SectActionResult::err(
            "invalid_member",
            "must be a living cultivator",
        ));
    }
    if db
        .sects
        .get(sect_id)
        .is_none_or(|s| s.status.as_deref() != Some("active"))
    {
        return Ok(SectActionResult::err("sect_inactive", "sect is not active"));
    }
    // Block switching directly from an existing sect (`RC6-03-P2-25`, `sect_members.gd:655`).
    if p_snap
        .sect_id
        .as_deref()
        .is_some_and(|s| !s.trim().is_empty())
    {
        return Ok(SectActionResult::err(
            "already_in_sect",
            "must leave current sect before joining another",
        ));
    }
    // Enforce `join_realm_floor` (`RC6-03-P2-25`, `sect_members.gd:659`).
    if p_snap.realm_index < mcfg.join_realm_floor {
        return Ok(SectActionResult::err(
            "realm",
            "realm is below the sect join floor",
        ));
    }
    let key = standing_key(sect_id, person_id);
    let recruit_line = recruit_line_of(mcfg, db, sect_id);
    if let Some(st) = db.standing.get(&key) {
        if st
            .extras
            .get("expelled_from_sect")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        {
            return Ok(SectActionResult::err(
                "expelled",
                "must atone expulsion first",
            ));
        }
        if st.standing <= mcfg.hostile_threshold {
            return Ok(SectActionResult::err("hostile", "standing too low"));
        }
        if st.standing < recruit_line {
            return Ok(SectActionResult::err(
                "standing",
                "standing below recruit line",
            ));
        }
    } else if recruit_line > 0.0 {
        return Ok(SectActionResult::err(
            "standing",
            "standing below recruit line",
        ));
    }
    if let (Some(p), Some(sect)) = (db.people.get(person_id), db.sects.get(sect_id)) {
        if p.is_player {
            let loc = p.location_id.as_deref().unwrap_or("").trim();
            if !place_accepts_sect_join(db, sect_id, sect, loc) {
                return Ok(SectActionResult::err(
                    "wrong_location",
                    "must be at the sect seat or a sect branch hall to join",
                ));
            }
        }
        if !is_no_lean(sect) && !admits_outer(&mcfg.admission, sect, p) {
            return Ok(SectActionResult::err(
                "admission_root",
                "spiritual root does not meet sect admission floor",
            ));
        }
    }
    let pid_s = person_id.to_string();
    sync_rank_transition(db, person_id, Some(sect_id), Some(join_rank))?;
    if let Some(sect) = db.sects.get_mut(sect_id)
        && !sect.members.contains(&pid_s)
    {
        sect.members.push(pid_s);
    }
    Ok(SectActionResult::ok(join_rank))
}

/// Leaves `sect_id`, applying F10 desertion penalty (`-40`, capped at `-30`) when non-amicable.
pub fn leave_sect(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    amicable: bool,
) -> SimResult<SectActionResult> {
    if db.sects.get(sect_id).is_none() {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    }
    let sid_s = sect_id.to_string();
    if db
        .people
        .get(person_id)
        .is_none_or(|p| p.sect_id.as_deref() != Some(sid_s.as_str()))
    {
        return Ok(SectActionResult::err(
            "not_member",
            "not a member of this sect",
        ));
    }
    let pid_s = person_id.to_string();
    let mut was_leader = false;
    if let Some(sect) = db.sects.get_mut(sect_id) {
        sect.members.retain(|m| m != &pid_s);
        if sect.leader_id.as_deref() == Some(pid_s.as_str()) {
            sect.leader_id = None;
            was_leader = true;
        }
    }
    sync_rank_transition(db, person_id, None, None)?;
    if !amicable {
        let key = standing_key(sect_id, person_id);
        let prev_st = db.standing.get(&key).map_or(0.0, |r| r.standing);
        // Apply full penalty through `change_standing` so `enforcement_warning` is always synced (`RC15-3B-P2-15`).
        let needed_delta = (-40.0_f64).min(-30.0 - prev_st);
        let _ = change_standing(db, sect_id, person_id, needed_delta, 0.0);
    }
    if was_leader
        && db
            .sects
            .get(sect_id)
            .is_some_and(|s| s.status.as_deref() == Some("active"))
    {
        let (yr, sn, _) = current_abs_season(db);
        let _ =
            crate::sects::succession::force_succession(db, sect_id, None, "leader_left", yr, sn);
    }
    Ok(SectActionResult::ok("left"))
}

/// Promotes `person_id` to `target_rank` if realm, contribution, and standing meet F13 gates
/// without skipping ranks (`RC6-03-P2-25`).
pub fn promote_member(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    target_rank: &str,
    min_realm: i64,
    cost_contrib: f64,
    min_standing: f64,
) -> SimResult<SectActionResult> {
    let mcfg = members_config_for(None);
    let sid_s = sect_id.to_string();
    let Some(p) = db.people.get(person_id) else {
        return Ok(SectActionResult::err("not_found", "member not found"));
    };
    if !p.alive || p.is_beast {
        return Ok(SectActionResult::err(
            "invalid_member",
            "member not eligible",
        ));
    }
    if p.sect_id.as_deref() != Some(sid_s.as_str()) {
        return Ok(SectActionResult::err(
            "not_member",
            "not a member of this sect",
        ));
    }
    let cur_rank = p.sect_rank.as_deref().unwrap_or("ngoai_mon");
    let Some(target_ord) = rank_order_opt(target_rank) else {
        return Ok(SectActionResult::err("invalid_rank", "unknown target rank"));
    };
    if target_rank == "tong_chu" {
        return Ok(SectActionResult::err(
            "invalid_rank",
            "tong_chu cannot be reached via promote_member",
        ));
    }
    if target_ord <= rank_order(cur_rank) {
        return Ok(SectActionResult::err(
            "invalid_rank",
            "target rank must be higher than current rank",
        ));
    }
    // Block rank skipping along the canonical promotion ladder (`RC6-03-P2-25`, `sect_members.gd:746`).
    let canon_cur = canonical_ladder_rank(cur_rank);
    let allowed_next = match canon_cur {
        "ngoai_mon" => {
            target_rank == "noi_mon" || (cur_rank == "tap_dich" && target_rank == "ngoai_mon")
        }
        "noi_mon" => target_rank == "truong_lao",
        _ => false,
    };
    if !allowed_next {
        return Ok(SectActionResult::err(
            "rank_skip",
            "must advance one rank step at a time",
        ));
    }
    if target_ord >= 2
        && let Some(sect) = db.sects.get(sect_id)
        && !is_no_lean(sect)
        && !admits_core(&mcfg.admission, sect, p, None, 1.0)
    {
        return Ok(SectActionResult::err(
            "admission_root",
            "spiritual root does not meet core rank floor",
        ));
    }
    let realm = p.realm_index;
    if realm < min_realm {
        return Ok(SectActionResult::err("realm", "realm too low"));
    }
    let key = standing_key(sect_id, person_id);
    let (st, contrib) = db
        .standing
        .get(&key)
        .map_or((0.0, 0.0), |r| (r.standing, r.contribution));
    if st < min_standing {
        return Ok(SectActionResult::err("standing", "standing too low"));
    }
    if contrib + 1e-9 < cost_contrib {
        return Ok(SectActionResult::err(
            "contribution",
            "insufficient contribution",
        ));
    }
    if let Some(rec) = db.standing.get_mut(&key) {
        rec.contribution = (rec.contribution - cost_contrib).max(0.0);
    }
    sync_rank_transition(db, person_id, Some(sect_id), Some(target_rank))?;
    Ok(SectActionResult::ok(target_rank))
}

/// Atones expulsion from `sect_id` by transferring `fine_stones` into the sect treasury.
pub fn atone_sect_expulsion(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    fine_stones: f64,
) -> SimResult<SectActionResult> {
    atone_sect_expulsion_with_gd(db, None, sect_id, person_id, fine_stones)
}

/// Atones expulsion validating cooldown (`expulsion_season` / `expelled_at_season`),
/// realm-scaled `atonement_stone_cost_base`, data-driven `atonement_standing_reset`,
/// and clearing `expulsion_season`/`expelled_at_season` (`RC6-03-P2-25`).
pub fn atone_sect_expulsion_with_gd(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    sect_id: SectId,
    person_id: PersonId,
    fine_stones: f64,
) -> SimResult<SectActionResult> {
    let mcfg = members_config_for(gd);
    let key = standing_key(sect_id, person_id);
    let (_, _, abs_s) = current_abs_season(db);
    let realm_idx = db.people.get(person_id).map_or(0, |p| p.realm_index);
    let (cd_seasons, min_fine, standing_reset) = atonement_terms_from_cfg(&mcfg, realm_idx);
    let (expelled, unlock_s) = db.standing.get(&key).map_or((false, None), |r| {
        let exp = r
            .extras
            .get("expelled_from_sect")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let unl = r
            .extras
            .get("atonement_unlock_season")
            .and_then(Value::as_i64)
            .or_else(|| {
                r.extras
                    .get("expulsion_season")
                    .or_else(|| r.extras.get("expelled_at_season"))
                    .and_then(Value::as_i64)
                    .map(|s| s + cd_seasons)
            });
        (exp, unl)
    });
    if !expelled {
        return Ok(SectActionResult::err(
            "not_expelled",
            "not expelled from this sect",
        ));
    }
    if let Some(unlock) = unlock_s
        && abs_s < unlock
    {
        return Ok(SectActionResult::err(
            "cooldown",
            "atonement cooldown has not expired",
        ));
    }
    if fine_stones + 1e-9 < min_fine {
        return Ok(SectActionResult::err(
            "insufficient_fine",
            "atonement fine is below the realm-scaled minimum",
        ));
    }
    let eff_fine = fine_stones.max(min_fine);
    let payer = holder_of(db, person_id);
    if db.ledger.balance(&payer) + 1e-9 < eff_fine {
        return Ok(SectActionResult::err("funds", "insufficient stones"));
    }
    if eff_fine > 0.0 {
        db.ledger.transfer(
            &payer,
            &Holder::Sect(sect_id),
            eff_fine,
            &MoneyCause::Moved("sect_atonement".to_owned()),
        )?;
    }
    let recruit_floor = recruit_line_of(&mcfg, db, sect_id).max(0.0);
    let target_st = standing_reset.max(recruit_floor);
    if let Some(rec) = db.standing.get_mut(&key) {
        rec.extras.shift_remove("expelled_from_sect");
        rec.extras.shift_remove("enforcement_warning");
        rec.extras.shift_remove("expulsion_reason");
        rec.extras.shift_remove("atonement_unlock_season");
        rec.extras.shift_remove("expulsion_season");
        rec.extras.shift_remove("expelled_at_season");
        rec.standing = rec.standing.max(target_st);
    }
    Ok(SectActionResult::ok("atoned"))
}

/// Nudges one sect policy dial (`tax`, `expansion`, `openness`, `war_readiness`, `recruitment`),
/// deriving `abs_season` from `db.world.w_clock` (`IC-W15-M2-07`, `RC15-3B-P1-04`).
pub fn apply_sect_lever(
    db: &mut WorldDb,
    sect_id: SectId,
    dial: &str,
    delta: i64,
) -> SimResult<SectActionResult> {
    let (_, _, abs_season) = current_abs_season(db);
    apply_sect_lever_at(db, sect_id, dial, delta, abs_season)
}

/// Nudges one sect policy dial at explicit `abs_season` (`IC-W15-M2-07`, `RC15-3B-P1-04`):
/// rejects inactive sects, caps `compact_keeper` `expansion <= 1`, and persists
/// `sect.extras["dial_bias"][dial] = {"dir": delta.signum(), "expires_season": abs_season + 8}`.
pub fn apply_sect_lever_at(
    db: &mut WorldDb,
    sect_id: SectId,
    dial: &str,
    delta: i64,
    abs_season: i64,
) -> SimResult<SectActionResult> {
    if !ALLOWED_DIALS.contains(&dial) {
        return Ok(SectActionResult::err("invalid_dial", "unknown sect dial"));
    }
    let Some(sect) = db.sects.get_mut(sect_id) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    if sect.status.as_deref() != Some("active") {
        return Ok(SectActionResult::err("sect_inactive", "sect is not active"));
    }
    let is_ck = sect
        .doctrine
        .as_ref()
        .or_else(|| sect.extras.get("doctrine"))
        .and_then(Value::as_str)
        == Some("compact_keeper");
    let cap_hi = if is_ck && dial == "expansion" { 1 } else { 4 };
    let mut dials = match sect.dials.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    let cur = dials.get(dial).and_then(Value::as_i64).unwrap_or(2);
    let next = (cur + delta).clamp(0, cap_hi);
    dials.insert(dial.to_owned(), Value::from(next));
    sect.dials = Some(Value::Object(dials));
    if delta != 0 {
        let mut bias = match sect.extras.shift_remove("dial_bias") {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        let mut entry = Map::new();
        entry.insert("dir".to_owned(), Value::from(delta.signum()));
        entry.insert("expires_season".to_owned(), Value::from(abs_season + 8));
        bias.insert(dial.to_owned(), Value::Object(entry));
        sect.extras
            .insert("dial_bias".to_owned(), Value::Object(bias));
    }
    Ok(SectActionResult::ok(format!("{dial}={next}")))
}

/// Adopts `disciple_id` as a `su_do` disciple of `master_id`.
pub fn adopt_disciple(
    db: &mut WorldDb,
    master_id: PersonId,
    disciple_id: PersonId,
    abs_season: i64,
) -> SectActionResult {
    if add_pinned(db, master_id, disciple_id, "su_do", abs_season) {
        SectActionResult::ok("adopted")
    } else {
        SectActionResult::err("bond_conflict", "cannot adopt disciple")
    }
}

pub(super) fn holder_of(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}
