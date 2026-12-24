//! Sect membership, standing (F10), ranks, and player/NPC sect action helpers.
//!
//! Covers: join, leave, promote, atone expulsion, buy item, learn manual, lever,
//! adopt disciple, and dispatch disciple errand.

use serde_json::{Map, Value};
use sim_core::{PersonId, SectId, SimError, SimResult};
use sim_data::{DataVal, GameData, StandingRecord};
use sim_state::{Holder, MoneyCause, WorldDb};

use crate::ties::add_pinned;

/// Canonical rank ordering from servitor (`0`) to sect head (`9`).
#[must_use]
pub fn rank_order(rank: &str) -> u8 {
    match rank {
        "tap_dich" => 0,
        "ngoai_mon" => 1,
        "noi_mon" => 2,
        "chap_su" => 3,
        "chan_truyen" => 4,
        "khach_khanh" => 5,
        "truong_lao" => 6,
        "thai_thuong" => 7,
        "retired_head" => 8,
        "tong_chu" => 9,
        _ => 1,
    }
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
    let out = rec.standing;
    db.standing.insert(key, rec);
    out
}

/// Joins `person_id` to `sect_id` at `join_rank` (`"ngoai_mon"` default).
pub fn join_sect(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    join_rank: &str,
) -> SimResult<SectActionResult> {
    if db
        .sects
        .get(sect_id)
        .is_none_or(|s| s.status.as_deref() != Some("active"))
    {
        return Ok(SectActionResult::err("sect_inactive", "sect is not active"));
    }
    let key = standing_key(sect_id, person_id);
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
        if st.standing <= -30.0 {
            return Ok(SectActionResult::err("hostile", "standing too low"));
        }
    }
    sync_rank_transition(db, person_id, Some(sect_id), Some(join_rank))?;
    if let Some(sect) = db.sects.get_mut(sect_id) {
        let pid_s = person_id.to_string();
        if !sect.members.contains(&pid_s) {
            sect.members.push(pid_s);
        }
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
    let pid_s = person_id.to_string();
    if let Some(sect) = db.sects.get_mut(sect_id) {
        sect.members.retain(|m| m != &pid_s);
        if sect.leader_id.as_deref() == Some(pid_s.as_str()) {
            sect.leader_id = None;
        }
    }
    sync_rank_transition(db, person_id, None, None)?;
    if !amicable {
        let st = change_standing(db, sect_id, person_id, -40.0, 0.0);
        let key = standing_key(sect_id, person_id);
        if let Some(rec) = db.standing.get_mut(&key) {
            rec.standing = st.min(-30.0);
            rec.extras
                .insert("expelled_from_sect".to_owned(), Value::Bool(true));
        }
    }
    Ok(SectActionResult::ok("left"))
}

/// Promotes `person_id` to `target_rank` if realm, contribution, and standing meet F13 gates.
pub fn promote_member(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    target_rank: &str,
    min_realm: i64,
    cost_contrib: f64,
    min_standing: f64,
) -> SimResult<SectActionResult> {
    let realm = db.people.get(person_id).map_or(0, |p| p.realm_index);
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
    let payer = holder_of(db, person_id);
    if db.ledger.balance(&payer) + 1e-9 < fine_stones.max(0.0) {
        return Ok(SectActionResult::err("funds", "insufficient stones"));
    }
    if fine_stones > 0.0 {
        db.ledger.transfer(
            &payer,
            &Holder::Sect(sect_id),
            fine_stones,
            &MoneyCause::Moved("sect_atonement".to_owned()),
        )?;
    }
    let key = standing_key(sect_id, person_id);
    if let Some(rec) = db.standing.get_mut(&key) {
        rec.extras.shift_remove("expelled_from_sect");
        rec.standing = rec.standing.max(0.0);
    }
    Ok(SectActionResult::ok("atoned"))
}

/// Buys a sect store item, routing stones from `person_id` to `sect_id` and debiting contribution.
pub fn buy_sect_item(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    cost_stones: f64,
    cost_contrib: f64,
) -> SimResult<SectActionResult> {
    let key = standing_key(sect_id, person_id);
    let contrib = db.standing.get(&key).map_or(0.0, |r| r.contribution);
    if contrib + 1e-9 < cost_contrib {
        return Ok(SectActionResult::err(
            "contribution",
            "insufficient contribution",
        ));
    }
    let payer = holder_of(db, person_id);
    if db.ledger.balance(&payer) + 1e-9 < cost_stones.max(0.0) {
        return Ok(SectActionResult::err("funds", "insufficient stones"));
    }
    if cost_stones > 0.0 {
        db.ledger.transfer(
            &payer,
            &Holder::Sect(sect_id),
            cost_stones,
            &MoneyCause::Moved("sect_shop".to_owned()),
        )?;
    }
    if cost_contrib > 0.0
        && let Some(rec) = db.standing.get_mut(&key)
    {
        rec.contribution = (rec.contribution - cost_contrib).max(0.0);
    }
    Ok(SectActionResult::ok("purchased"))
}

/// Learns a sect manual by spending contribution points.
pub fn learn_sect_manual(
    db: &mut WorldDb,
    sect_id: SectId,
    person_id: PersonId,
    tech_id: &str,
    cost_contrib: f64,
) -> SectActionResult {
    let key = standing_key(sect_id, person_id);
    let contrib = db.standing.get(&key).map_or(0.0, |r| r.contribution);
    if contrib + 1e-9 < cost_contrib {
        return SectActionResult::err("contribution", "insufficient contribution");
    }
    if let Some(rec) = db.standing.get_mut(&key) {
        rec.contribution = (rec.contribution - cost_contrib).max(0.0);
    }
    if let Some(p) = db.people.get_mut(person_id) {
        let key = tech_id.to_owned();
        if !p.techniques.contains_key(&key) {
            p.techniques.insert(
                key,
                sim_data::records_entities::PersonTechRecord {
                    id: Some(tech_id.to_owned()),
                    level: Some(1),
                    source: Some("sect".to_owned()),
                    ..sim_data::records_entities::PersonTechRecord::default()
                },
            );
        }
    }
    SectActionResult::ok(tech_id)
}

/// Nudges one sect policy dial (`tax`, `expansion`, `openness`, `war_readiness`, `recruitment`) within `0..=4`.
pub fn apply_sect_lever(
    db: &mut WorldDb,
    sect_id: SectId,
    dial: &str,
    delta: i64,
) -> SimResult<SectActionResult> {
    let Some(sect) = db.sects.get_mut(sect_id) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    let mut dials = match sect.dials.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    let cur = dials.get(dial).and_then(Value::as_i64).unwrap_or(2);
    let next = (cur + delta).clamp(0, 4);
    dials.insert(dial.to_owned(), Value::from(next));
    sect.dials = Some(Value::Object(dials));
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

/// Dispatches a disciple errand consuming `cost_stones` (if any) via `MoneyLedger` and awarding contribution.
pub fn dispatch_disciple_errand(
    db: &mut WorldDb,
    sect_id: SectId,
    disciple_id: PersonId,
    reward_stones: f64,
    reward_contrib: f64,
) -> SimResult<SectActionResult> {
    if reward_stones > 0.0 {
        let dest = holder_of(db, disciple_id);
        let pay = reward_stones.min(db.ledger.balance(&Holder::Sect(sect_id)));
        if pay > 0.0 {
            db.ledger.transfer(
                &Holder::Sect(sect_id),
                &dest,
                pay,
                &MoneyCause::Moved("errand".to_owned()),
            )?;
        }
    }
    let _ = change_standing(db, sect_id, disciple_id, 1.0, reward_contrib);
    Ok(SectActionResult::ok("dispatched"))
}

/// Promotion requirements parsed from `gd.sects_members.config["promotion"]`.
#[derive(Debug, Clone, PartialEq)]
pub struct PromotionStep {
    pub next_rank: String,
    pub min_realm: i64,
    pub cost_contrib: f64,
    pub min_standing: f64,
}

/// Resolves promotion step requirements from `gd.sects_members` matching `sects_members.json:promotion`.
#[must_use]
pub fn promotion_step_from_gd(gd: &GameData, cur_rank: &str) -> Option<PromotionStep> {
    let next_rank = match cur_rank {
        "tap_dich" => "ngoai_mon",
        "ngoai_mon" => "noi_mon",
        "noi_mon" | "chan_truyen" => "truong_lao",
        _ => return None,
    };
    let promo = gd
        .sects_members
        .config
        .get("promotion")
        .and_then(|v| v.get(next_rank));
    let (def_realm, def_contrib, def_st) = match next_rank {
        "ngoai_mon" => (0, 10.0, 0.0),
        "noi_mon" => (1, 400.0, 0.0),
        "truong_lao" => (2, 3000.0, 40.0),
        _ => (1, 400.0, 0.0),
    };
    let min_realm = promo
        .and_then(|p| {
            p.get("realm")
                .or_else(|| p.get("realm_min"))
                .or_else(|| p.get("min_realm"))
        })
        .and_then(DataVal::as_i64)
        .unwrap_or(def_realm);
    let cost_contrib = promo
        .and_then(|p| p.get("contribution").or_else(|| p.get("cost_contrib")))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_contrib);
    let min_standing = promo
        .and_then(|p| p.get("standing").or_else(|| p.get("min_standing")))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_st);
    Some(PromotionStep {
        next_rank: next_rank.to_owned(),
        min_realm,
        cost_contrib,
        min_standing,
    })
}

/// Returns the authored archetype slug for `sect_key` from `gd.sects_members`.
#[must_use]
pub fn sect_archetype_from_gd<'a>(gd: &'a GameData, sect_key: &str) -> Option<&'a str> {
    gd.sects_members
        .sect_archetypes
        .get(&sect_key.to_owned())
        .map(String::as_str)
}

/// Returns the teaching manual library for `sect_key` from `gd.sects_teaching`.
#[must_use]
pub fn sect_teaching_entries<'a>(gd: &'a GameData, sect_key: &str) -> &'a [DataVal] {
    gd.sects_teaching
        .sects
        .get(&sect_key.to_owned())
        .map(Vec::as_slice)
        .unwrap_or(&[])
}

/// Returns the contribution cost for a manual/item of `tier` from `gd.sects_teaching`.
#[must_use]
pub fn teaching_contrib_cost(gd: &GameData, tier: usize) -> f64 {
    let costs = &gd.sects_teaching.cost_contribution;
    if costs.is_empty() {
        return match tier {
            0 => 5.0,
            1 => 15.0,
            2 => 40.0,
            3 => 100.0,
            _ => 220.0,
        };
    }
    let idx = tier.min(costs.len() - 1);
    f64::from(costs[idx].max(1))
}

/// Returns the authored cong phap pool for `sect_key` from `gd.sects_teaching`.
#[must_use]
pub fn sect_cong_phap_pool<'a>(gd: &'a GameData, sect_key: &str) -> &'a [DataVal] {
    gd.sects_teaching
        .cong_phap
        .get(&sect_key.to_owned())
        .map(Vec::as_slice)
        .unwrap_or(&[])
}

/// Returns disciple errand reward parameters `(stones, contrib, seasons)` from `gd.sects_members`.
#[must_use]
pub fn disciple_errand_params(
    gd: &GameData,
    realm_index: i64,
    errand_kind: &str,
) -> (f64, f64, i64) {
    let cfg = gd.sects_members.config.get("disciple_errand");
    let scale = [1.0, 4.0, 20.0, 100.0, 500.0][realm_index.clamp(0, 4) as usize];
    let tu_vi_mult = cfg
        .and_then(|c| c.get("errand_tu_vi_budget_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let base_lt = cfg
        .and_then(|c| c.get("base_stones").or_else(|| c.get("lt_base")))
        .and_then(DataVal::as_f64)
        .unwrap_or(15.0 * (tu_vi_mult / 0.25).max(0.2));
    let base_cp = cfg
        .and_then(|c| c.get("base_contrib").or_else(|| c.get("contribution")))
        .and_then(DataVal::as_f64)
        .unwrap_or(8.0);
    let base_seas = cfg
        .and_then(|c| {
            c.get("errand_cooldown_seasons")
                .or_else(|| c.get("seasons"))
        })
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .max(1);
    let kind_mult = match errand_kind {
        "herb_gather" | "gather" => 1.0,
        "patrol" | "guard" => 1.2,
        "diplomacy" | "trade" => 1.4,
        "hunt" | "ruin" => 1.8,
        _ => 1.0,
    };
    (base_lt * scale * kind_mult, base_cp * kind_mult, base_seas)
}

fn holder_of(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}
