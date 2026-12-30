//! Authoritative breakthrough quote (`T-024`), compiled-profile combat sustain/cap/`L1..L5`
//! telemetry, and dynamic `combat_talisman_cap` (`T-011`) split from `character_extra.rs`
//! to keep every file `<= 780` LOC.

#[path = "character_sustain.rs"]
mod character_sustain;
pub(crate) use character_sustain::{
    compute_combat_sustain_and_escape, compute_combat_talisman_cap,
};

use serde_json::Value;
use sim_api::BreakthroughQuoteDto;
use sim_core::PersonId;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::StatSheet;
use sim_rules::character::rules::{add_tam_ma, lifespan_max, vitality_floor};
use sim_rules::cultivation::attempt::{
    backlash_chance, breakthrough_condition, burn_cost, guard_success, q_desperate, q_retry,
};
use sim_rules::cultivation::ladder::at_bottleneck;
use sim_rules::cultivation::rules::{
    breakthrough_chance, breakthrough_extras_breakdown, breakthrough_talisman_bonus,
    failure_insight, failure_insight_cap_pp, failure_insight_next_step_pp, gate_factor,
};
use sim_rules::dao::{capability_param_f64, person_capabilities};
use sim_state::WorldDb;

use crate::views::fight::fight_compile::{CompileGraphs, build_full_sheet};
use crate::views::{is_item_not_lost_or_destroyed, is_pin_entry_active, item_template_id};

/// Pure read-only Breakthrough Pavilion (`tinh_that`) quote shared by Character & Tribulation views.
#[derive(Debug, Clone)]
pub(crate) struct ReadPavilionQuote {
    pub active: bool,
    pub label: Option<String>,
    pub fee_lt: f64,
    pub affordable: bool,
    pub tinh_that_pp: f64,
    pub backlash_mult: f64,
}

impl Default for ReadPavilionQuote {
    fn default() -> Self {
        Self {
            active: false,
            label: None,
            fee_lt: 0.0,
            affordable: false,
            tinh_that_pp: 0.0,
            backlash_mult: 1.0,
        }
    }
}

/// Evaluates an accessible `tinh_that` Breakthrough Pavilion at `person.location_id` without mutating state.
#[must_use]
pub(crate) fn read_pavilion_quote(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    default_label: &str,
) -> ReadPavilionQuote {
    let Some(loc) = person
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    else {
        return ReadPavilionQuote::default();
    };
    let Ok(pid) = person.id.parse::<PersonId>() else {
        return ReadPavilionQuote::default();
    };
    let Some(gp) = db.great_projects.get(loc) else {
        return ReadPavilionQuote::default();
    };
    if gp.kind != "tinh_that" {
        return ReadPavilionQuote::default();
    }
    sim_world::provinces::great_projects::init_great_project_config_from_gd(gd);
    if !sim_world::provinces::is_gp_complete_active(gp)
        || sim_world::provinces::check_gp_access(db, gp, pid).is_err()
    {
        return ReadPavilionQuote::default();
    }
    let eff_r = gp.refinement.max(0) as f64;
    let perk = gd
        .great_projects
        .kinds
        .get_by_key("tinh_that")
        .map(|k| &k.perk);
    let q_m = perk
        .and_then(|p| p.get("q_extras_pp_m"))
        .and_then(DataVal::as_f64)
        .unwrap_or(3.0);
    let q_c = perk
        .and_then(|p| p.get("q_extras_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let bl_c = perk
        .and_then(|p| p.get("backlash_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let z = q_c * (1.0 + eff_r);
    let tinh_that_pp = (q_m * (z / (1.0 + z))).max(0.0);
    let backlash_mult = (1.0 / (1.0 + bl_c * (1.0 + eff_r))).clamp(0.5, 1.0);
    let fee_lt = sim_world::provinces::compute_gp_use_fee(db, Some(gd), gp, pid).max(0) as f64;
    let balance = db.ledger.person_balance(pid).max(0.0);
    let affordable = fee_lt <= 0.0 || balance >= fee_lt;
    let label = gp
        .custom_name_en
        .as_deref()
        .filter(|s| !s.trim().is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| default_label.to_owned());
    ReadPavilionQuote {
        active: true,
        label: Some(label),
        fee_lt,
        affordable,
        tinh_that_pp,
        backlash_mult,
    }
}

/// Finds the highest-realm co-located living `su_do` or `dao_lu` protector (`ties.gd:1334-1391`).
#[must_use]
pub(crate) fn find_colocated_protector(person: &PersonRecord, db: &WorldDb) -> Option<String> {
    let loc = person
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())?;
    let pid = person.id.parse::<PersonId>().ok()?;
    let mut candidates: Vec<&PersonRecord> = Vec::new();
    for &tid in db.ties_by_person(pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let is_bond = tie
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| {
                m.get("su_do").is_some_and(is_pin_entry_active)
                    || m.get("dao_lu").is_some_and(is_pin_entry_active)
            });
        if !is_bond {
            continue;
        }
        let other = if tie.a == person.id { &tie.b } else { &tie.a };
        if let Some(o) = other
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            && o.alive
            && o.location_id.as_deref() == Some(loc)
        {
            candidates.push(o);
        }
    }
    candidates.sort_by(|a, b| {
        b.realm_index
            .cmp(&a.realm_index)
            .then_with(|| a.id.cmp(&b.id))
    });
    candidates.first().map(|p| p.name.clone())
}

fn bt_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.cultivation_realms_meta
        .sections
        .get("breakthrough")
        .and_then(|s| s.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

fn best_matching_pill(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
) -> Option<(String, i64, i64)> {
    let req_tag = gd
        .realms
        .iter()
        .nth((person.realm_index + 1).max(0) as usize)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("item_tag"))
        .and_then(DataVal::as_str)?;
    let mut best: Option<(String, i64, i64)> = None;
    for &iid in db.items_by_owner(&person.id) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.kind.as_deref() != Some("pill")
            || it.reserved.unwrap_or(false)
            || it.consigned.unwrap_or(false)
            || !is_item_not_lost_or_destroyed(it)
            || item_template_id(it) != Some(req_tag)
        {
            continue;
        }
        let qty = it.qty.unwrap_or(1.0);
        if !qty.is_finite() || qty <= 0.0 {
            continue;
        }
        let rank = it
            .quality
            .as_ref()
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
            .unwrap_or(0)
            .max(0);
        let q_int = qty.floor().max(0.0) as i64;
        let better = best.as_ref().is_none_or(|(bid, br, _)| {
            rank > *br || (rank == *br && it.id.as_str() < bid.as_str())
        });
        if better {
            best = Some((it.id.clone(), rank, q_int));
        }
    }
    best
}

fn has_available_pha_canh_talisman(person: &PersonRecord, db: &WorldDb) -> bool {
    db.items_by_owner(&person.id).iter().any(|&iid| {
        db.items.get(iid).is_some_and(|it| {
            it.kind.as_deref() == Some("talisman")
                && it.is_phu_bao != Some(true)
                && !it.reserved.unwrap_or(false)
                && !it.consigned.unwrap_or(false)
                && is_item_not_lost_or_destroyed(it)
                && it.qty.unwrap_or(1.0) > 0.0
                && item_template_id(it) == Some("pha_canh")
        })
    })
}

fn cap_used_flag(person: &PersonRecord, key: &str) -> bool {
    person
        .cap_used
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get(key))
        .and_then(Value::as_bool)
        == Some(true)
}

/// Computes the authoritative server [`BreakthroughQuoteDto`] matching v1
/// `Advisor.breakthrough_attempt_quote` & `project_breakthrough_failure_state` (`T-024`).
#[must_use]
pub(crate) fn compute_breakthrough_quote(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    sheet: &StatSheet,
    graphs: CompileGraphs<'_>,
) -> Option<BreakthroughQuoteDto> {
    if gd.realms.is_empty() {
        return None;
    }
    let max_realm = gd.realms.len().saturating_sub(1) as i64;
    if person.realm_index >= max_realm {
        return None;
    }
    let eff_density = crate::actions::land_density::stacked_density(db, gd, person, sheet).max(0.1);
    let cond = breakthrough_condition(person, gd, eff_density);
    let best_pill = best_matching_pill(person, db, gd);
    let is_pill = best_pill.is_some() && cond.met;
    let (pill_id, pill_rank, held_pills) = match best_pill {
        Some((id, rank, qty)) if cond.met => (Some(id), rank, qty),
        Some((id, _, _)) => (Some(id), -1, 0),
        None => (None, -1, 0),
    };

    let pav = read_pavilion_quote(person, db, gd, "Tĩnh Thất");
    let use_pav = pav.active && pav.affordable;
    let eff_tinh_that_pp = if use_pav { pav.tinh_that_pp } else { 0.0 };
    let eff_pav_backlash = if use_pav { pav.backlash_mult } else { 1.0 };

    let talisman_bonus = breakthrough_talisman_bonus(gd);
    let gate = gate_factor(gd, person.realm_index);
    let talisman_bonus_pp = talisman_bonus * 100.0;
    let talisman_effective_pp = talisman_bonus_pp * gate;

    let tal_used = person.talisman_used.unwrap_or(false)
        || person
            .extras
            .get(&format!(
                "breakthrough_talisman_used:{}",
                person.realm_index
            ))
            .and_then(Value::as_bool)
            == Some(true);
    let bare_odds = breakthrough_chance(person, gd, sheet, -1, false, 0.0)
        .total
        .clamp(0.0, 1.0);
    let base_odds = breakthrough_chance(person, gd, sheet, pill_rank, false, eff_tinh_that_pp)
        .total
        .clamp(0.0, 1.0);
    let base_with_tal = if is_pill && !tal_used {
        breakthrough_chance(person, gd, sheet, pill_rank, true, eff_tinh_that_pp)
            .total
            .clamp(0.0, 1.0)
    } else {
        base_odds
    };

    let caps = person_capabilities(person);
    let step_used = cap_used_flag(person, "22") || cap_used_flag(person, "23");
    let max_life = lifespan_max(person, gd, sheet).total;
    let life_left = (max_life - person.age).max(0.0);
    let cap22_years = capability_param_f64(gd, 22, "years_left", 5.0);
    let mut cap22_active = false;
    let mut odds = base_odds;
    let mut odds_with_tal = base_with_tal;
    if is_pill && caps.contains(&22) && !step_used && life_left < cap22_years {
        let s_guard = guard_success(person, gd, held_pills, base_odds);
        odds = q_desperate(gd, base_odds, 0.0, s_guard).clamp(0.0, 1.0);
        odds_with_tal = if tal_used {
            odds
        } else {
            let tau = talisman_bonus * gate;
            let base_q_tal = (base_with_tal - tau).max(0.0);
            let s_guard_tal = guard_success(person, gd, held_pills, base_q_tal);
            (q_desperate(gd, base_q_tal, tau, s_guard_tal) + tau).clamp(0.0, 1.0)
        };
        cap22_active = true;
    }

    let eb = breakthrough_extras_breakdown(person, gd, sheet, pill_rank, eff_tinh_that_pp);
    let ov_mit = if is_pill {
        eb.backlash_mitigation_frac
    } else {
        0.0
    };
    let ov_mult = 1.0 - ov_mit;

    let protector_name = find_colocated_protector(person, db);
    let (prot_tu_vi_mult, prot_tam_ma_mult) = if protector_name.is_some() {
        (0.70, 0.70)
    } else {
        (1.0, 1.0)
    };

    let safe = sheet.has_flag("safe_failure");
    let safe_mult = if safe {
        gd.character_edges
            .sections
            .get("player")
            .and_then(|p| p.get("safe_failure_tam_ma_mult"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.5)
            .max(0.0)
    } else {
        1.0
    };
    let raw_tv_loss = if safe {
        0.0
    } else {
        person.tu_vi * bt_f64(gd, "failure_tu_vi_loss_pct", 0.3) * ov_mult
    };
    let raw_tm_input =
        bt_f64(gd, "failure_tam_ma_gain", 15.0) * safe_mult * eff_pav_backlash * ov_mult;
    let mut sim_p = person.clone();
    sim_p.tu_vi = (sim_p.tu_vi - raw_tv_loss * prot_tu_vi_mult).max(0.0);
    let fail_tam_ma_gain = add_tam_ma(&mut sim_p, gd, sheet, raw_tm_input * prot_tam_ma_mult);
    let vit_loss = bt_f64(gd, "failure_khi_huyet_loss_frac", 0.4);
    sim_p.vitality = (sim_p.vitality - vit_loss).max(vitality_floor(gd));
    if is_pill {
        sim_p.attempt_log.push(odds.into());
        sim_p.failed_pills += 1;
    } else {
        sim_p.bare_attempts += 1;
    }

    let backlash_after_fail_pct = backlash_chance(&sim_p, gd, sheet, eff_pav_backlash)
        .total
        .clamp(0.0, 100.0);
    let lethal_threshold = bt_f64(gd, "backlash_death_tam_ma_threshold", 90.0);
    let lethal_given_fail = if sim_p.tam_ma >= lethal_threshold - 1e-9 {
        backlash_after_fail_pct / 100.0
    } else {
        0.0
    };
    let failure_is_lethal = lethal_given_fail > 0.0;
    let lethal_chance_pct = (1.0 - odds) * lethal_given_fail * 100.0;

    let burn_age_cost = burn_cost(person, gd);
    let burn_life_eligible = is_pill
        && caps.contains(&23)
        && !step_used
        && !cap22_active
        && burn_age_cost > 0.0
        && life_left > burn_age_cost;
    let projected_fail_tam_ma = sim_p.tam_ma;
    let (raw_retry, raw_comb) = if burn_life_eligible {
        let mut retry_p = sim_p;
        retry_p.age += burn_age_cost;
        let retry_sh = build_full_sheet(&retry_p, db, gd, graphs);
        let q_no_tal =
            breakthrough_chance(&retry_p, gd, &retry_sh, pill_rank, false, eff_tinh_that_pp)
                .total
                .clamp(0.0, 1.0);
        let r_c = q_retry(
            gd,
            q_no_tal,
            failure_insight(gd, retry_p.failed_pills),
            guard_success(&retry_p, gd, (held_pills - 1).max(0), q_no_tal),
            gate,
        )
        .clamp(0.0, 1.0);
        let comb =
            (odds + ((1.0 - odds) * (1.0 - lethal_given_fail)).max(0.0) * r_c).clamp(0.0, 1.0);
        (r_c, comb)
    } else {
        (0.0, odds)
    };
    let burn_life_available = burn_life_eligible && raw_retry > 1e-9;
    let (retry_chance, combined_chance) = if burn_life_available {
        (raw_retry, raw_comb)
    } else {
        (0.0, odds)
    };

    let cracking_bonus_pp = failure_insight(gd, person.failed_pills) * 100.0;
    let cracking_effective_pp = cracking_bonus_pp * gate;
    let cracking_cap_pp = failure_insight_cap_pp(gd);
    let cracking_next_step_effective_pp =
        failure_insight_next_step_pp(gd, person.failed_pills) * gate;
    let next_er = gd
        .realms
        .iter()
        .nth((person.realm_index.max(0) as usize) + 1)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref());
    let raw_base_frac = if is_pill {
        next_er
            .and_then(|er| er.get("pill_chance"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.02)
    } else {
        next_er
            .and_then(|er| er.get("base_chance"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.003)
    };
    let post_suppression_base_pp = raw_base_frac * gate * 100.0;
    let post_suppression_extras_pp = if is_pill {
        eb.effective_extras_pp * gate
    } else {
        0.0
    };
    let perk_pp = if is_pill {
        let srcs = sheet.perk_breakthrough_sources();
        if !srcs.is_empty() {
            srcs.iter().map(|(_, v)| *v).sum()
        } else {
            sheet.perk_breakthrough()
        }
    } else {
        0.0
    };
    let post_suppression_perk_pp = perk_pp * gate;
    let cond_pts = if cond.met { 25.0 } else { 0.0 };
    let pill_pts = if is_pill {
        25.0 + 10.0 * (pill_rank.clamp(0, 3) as f64 / 3.0)
    } else {
        0.0
    };
    let extras_pts = if is_pill && eb.ceiling_pp > 0.0 {
        20.0 * (eb.effective_extras_pp / eb.ceiling_pp).clamp(0.0, 1.0)
    } else {
        0.0
    };
    let cracking_pts = if cracking_cap_pp > 0.0 {
        10.0 * (cracking_bonus_pp / cracking_cap_pp).clamp(0.0, 1.0)
    } else {
        0.0
    };
    let has_tal = is_pill && !tal_used && has_available_pha_canh_talisman(person, db);
    let support_pts = if has_tal { 6.0 } else { 0.0 }
        + if use_pav { 5.0 } else { 0.0 }
        + if protector_name.is_some() { 5.0 } else { 0.0 }
        + if !failure_is_lethal && projected_fail_tam_ma < 60.0 {
            4.0
        } else {
            0.0
        };
    let readiness_score_pct =
        (cond_pts + pill_pts + extras_pts + cracking_pts + support_pts).clamp(0.0, 100.0);
    let readiness_band = if readiness_score_pct >= 85.0 {
        "primed"
    } else if readiness_score_pct >= 60.0 {
        "prepared"
    } else if readiness_score_pct >= 35.0 {
        "risky"
    } else {
        "unprepared"
    };

    Some(BreakthroughQuoteDto {
        at_bottleneck: at_bottleneck(person, gd),
        is_pill,
        condition_met: cond.met,
        condition_kind: cond.kind,
        condition_text: cond.text,
        pill_id,
        pill_rank: pill_rank as i32,
        chance_pct: odds * 100.0,
        chance_with_talisman_pct: odds_with_tal * 100.0,
        bare_chance_pct: bare_odds * 100.0,
        talisman_bonus_pp,
        talisman_effective_pp,
        extras_pp: eb.raw_extras_pp,
        effective_extras_pp: eb.effective_extras_pp,
        soft_knee_pp: eb.soft_knee_pp,
        ceiling_pp: eb.ceiling_pp,
        overflow_pp: eb.overflow_pp,
        backlash_mitigation_frac: eb.backlash_mitigation_frac,
        fail_tam_ma_gain,
        projected_fail_tam_ma,
        backlash_after_fail_pct,
        lethal_threshold,
        failure_is_lethal,
        lethal_chance_pct,
        burn_life_available,
        burn_age_cost,
        retry_chance_pct: retry_chance * 100.0,
        combined_chance_pct: combined_chance * 100.0,
        cap22_active,
        pavilion_active: use_pav,
        pavilion_label: pav.label,
        pavilion_fee_lt: pav.active.then_some(pav.fee_lt),
        pavilion_affordable: pav.affordable,
        pavilion_backlash_mult: eff_pav_backlash,
        protector_name,
        protector_tu_vi_loss_mult: prot_tu_vi_mult,
        protector_tam_ma_gain_mult: prot_tam_ma_mult,
        gate_factor: Some(gate),
        failed_pill_attempts: Some(person.failed_pills.max(0) as u32),
        cracking_bonus_pp: Some(cracking_bonus_pp),
        cracking_effective_pp: Some(cracking_effective_pp),
        cracking_cap_pp: Some(cracking_cap_pp),
        cracking_next_step_effective_pp: Some(cracking_next_step_effective_pp),
        readiness_score_pct: Some(readiness_score_pct),
        readiness_band: Some(readiness_band.to_owned()),
        post_suppression_base_pp: Some(post_suppression_base_pp),
        post_suppression_extras_pp: Some(post_suppression_extras_pp),
        post_suppression_perk_pp: Some(post_suppression_perk_pp),
    })
}
