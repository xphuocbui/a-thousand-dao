//! Live `SectDetail` view builder extracted from `views/world.rs` (`<= 780` LOC, `T-066`).

#[path = "world_sect_parts.rs"]
mod parts;

use serde_json::Value;
use sim_api::{SectJoinEligibilityDto, SectView, SectWorkDto};
use sim_core::{IdKey, PersonId, SectId};
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

use self::parts::{
    build_sect_diplomacy, build_sect_levers, build_sect_members, build_sect_treasury_shop,
    build_sect_works, collect_sect_holdings,
};
use super::super::{len_u32, resolve_abs_season, resolve_person_id};
use super::world_province::province_owner_sect_id;

/// Builds a live [`SectView`] backed by `WorldDb::sects`, `by_sect`, and `MoneyLedger`.
#[must_use]
pub fn build_sect_detail(
    requested_sect_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> Option<SectView> {
    build_sect_detail_with_data(requested_sect_id, session, db, None)
}

/// Builds a live [`SectView`] enriched with `gd.sects_members`, `gd.sects_teaching`,
/// `gd.session_actions`, leader Elo, sovereign co-pay, and F11 join eligibility (`T-066`).
#[must_use]
pub fn build_sect_detail_with_data(
    requested_sect_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> Option<SectView> {
    let player_pid = resolve_person_id(None, session, db);
    let player_rec = player_pid.and_then(|pid| db.people.get(pid));
    let player_sect = player_rec.and_then(|p| p.sect_id.clone());

    let sid = requested_sect_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<SectId>().ok())
        .filter(|&id| db.sects.get(id).is_some())
        .or_else(|| {
            player_sect
                .as_deref()
                .and_then(|s| s.parse::<SectId>().ok())
                .filter(|&id| db.sects.get(id).is_some())
        })
        .or_else(|| db.sects.iter().next().map(|(id, _)| id))?;

    let sect = db.sects.get(sid)?;
    let leader_person = sect
        .leader_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
        .and_then(|pid| db.people.get(pid));
    let leader_name = leader_person.map(crate::views::display_person_name);
    let leader_realm_index = leader_person.map(|p| p.realm_index as i32);
    let leader_raw_elo = sect.leader_id.as_deref().and_then(|lid_s| {
        let rec = db.ratings.get(lid_s)?;
        rec.base
            .map(|b| b + rec.offset.unwrap_or(0.0))
            .or(rec.prev)
            .filter(|v| v.is_finite())
    });
    let leader_rating = leader_raw_elo.map(|raw| {
        gd.map_or(raw, |d| {
            sim_rules::cultivation::ladder::rating_power_number(d, raw) as f64
        })
    });

    let abs_season = resolve_abs_season(session, db);
    let diplomacy = build_sect_diplomacy(sect, db, abs_season);
    let members = build_sect_members(sid, db, gd);
    let works = build_sect_works(sect, db);
    let levers = build_sect_levers(sect, gd);
    let treasury_shop = build_sect_treasury_shop(sid, sect, abs_season, db, gd);

    // RC16-5C-02 / RC-W4R3-10: unified canonical + legacy standing lookup across view & gates.
    let standing_rec = player_pid.and_then(|pid| sim_world::sects::lookup_standing(db, sid, pid));
    let player_expelled = standing_rec
        .and_then(|s| s.extras.get("expelled_from_sect"))
        .and_then(Value::as_bool)
        == Some(true);

    // IC-W16-M1-10 & RC16-5C-30 & T-066: normalized sect sovereign priority fields.
    let pinned_wonder_id = sect
        .extras
        .get("pinned_wonder_id")
        .or_else(|| sect.extras.get("pinned_wonder"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let pinned_work_key = sect
        .extras
        .get("pinned_work_key")
        .or_else(|| sect.extras.get("pinned_work"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(normalize_pinned_work_key);
    let pinnable_wonders: Vec<SectWorkDto> = db
        .great_projects
        .iter()
        .filter(|(_, gp)| {
            gp.founder_sect_id.as_deref() == Some(sect.id.as_str())
                || gp
                    .province_id
                    .strip_prefix('v')
                    .and_then(|n| n.parse::<u32>().ok())
                    .and_then(sim_core::ProvinceId::from_u32)
                    .and_then(|vid| db.provinces.get(vid))
                    .is_some_and(|pr| {
                        province_owner_sect_id(pr, db).as_deref() == Some(sect.id.as_str())
                    })
        })
        .map(|(k, gp)| SectWorkDto {
            id: k.clone(),
            label: gp
                .custom_name_en
                .clone()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| gp.kind.replace('_', " ")),
            saved_lt: gp.pool_lt,
            due_lt: gp.target_cost,
        })
        .collect();

    let treasury_lt = db.ledger.sect_treasury(sid);
    let (holds_count, seat_facilities, talisman_hall_level) = collect_sect_holdings(sect, db);
    let bh_cfg = gd.and_then(|d| d.sects_members.config.get("beast_hall"));
    let beast_hall_price_lt = bh_cfg
        .and_then(|c| c.get("price_lt").or_else(|| c.get("cost_lt")))
        .and_then(DataVal::as_f64)
        .unwrap_or(144.0);
    let beast_hall_min_standing = bh_cfg
        .and_then(|c| c.get("min_standing"))
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0);

    let mcfg = sim_world::sects::members::members_config_for(gd);
    let p_realm_i64 = player_rec.map_or(0_i64, |p| p.realm_index);
    let p_realm = p_realm_i64.clamp(0, 4) as usize;
    let p_rank = player_rec
        .and_then(|p| p.sect_rank.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("ngoai_mon");
    let atonement_stone_cost =
        (mcfg.atonement_stone_cost_base * mcfg.atonement_stone_realm_mult[p_realm]).round();
    let atone_cd = mcfg.atonement_cooldown_seasons;
    let unlock_s = standing_rec
        .and_then(|s| {
            s.extras
                .get("atonement_unlock_season")
                .and_then(Value::as_i64)
                .or_else(|| {
                    s.extras
                        .get("expulsion_season")
                        .or_else(|| s.extras.get("expelled_at_season"))
                        .and_then(Value::as_i64)
                        .map(|e| e + atone_cd)
                })
        })
        .unwrap_or(0);
    let atonement_cooldown_left = (unlock_s - abs_season).max(0) as i32;
    let enforcement_warning = standing_rec
        .and_then(|s| {
            s.extras
                .get("warning_reason")
                .or_else(|| s.extras.get("expulsion_reason"))
                .or_else(|| s.extras.get("expelled_reason"))
                .and_then(Value::as_str)
        })
        .map(str::to_owned);
    let enforcement_warning_count = standing_rec
        .and_then(|s| s.extras.get("warning_count").and_then(Value::as_u64))
        .unwrap_or(0) as u32;

    let sect_active = sim_world::sects::is_sect_active(sect);
    let player_is_member = player_sect.as_deref() == Some(sect.id.as_str());
    let player_standing = standing_rec.map(|s| s.standing);

    // T-066 / RC-W4R3-02: authoritative stipend strictly from `assets/data/session_actions.json`
    // (0 for non-members, rivals, and inactive/fallen sects matching `pay_player_sect_stipend`).
    let (yearly_stipend_lt, yearly_stipend_cp, stipend_rank_mult) = if player_is_member
        && sect_active
    {
        crate::ticker::helpers::helpers_player::compute_player_sect_stipend(gd, p_realm_i64, p_rank)
    } else {
        (0.0, 0.0, 0.0)
    };
    let lever_costs =
        crate::actions::sects::player_diplo_costs(gd, "nudge_dial", p_realm_i64, p_rank);

    // T-066: authoritative conserved treasury co-pay from `sovereign_steering`.
    let ss_cfg = gd
        .and_then(|d| d.sects_members.config.get("politics"))
        .and_then(|p| p.get("player_diplomacy"))
        .and_then(|pd| pd.get("sovereign_steering"));
    let treasury_copay_share = ss_cfg
        .and_then(|s| s.get("treasury_copay_share"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5)
        .clamp(0.0, 1.0);
    let solvency_frac = ss_cfg
        .and_then(|s| s.get("treasury_solvency_floor"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25)
        .clamp(0.0, 1.0);
    let cur_year = if session.year > 0 {
        session.year
    } else {
        abs_season.div_euclid(4)
    };
    let treasury_copay_used = sect
        .extras
        .get("last_treasury_copay_year")
        .and_then(Value::as_i64)
        == Some(cur_year);
    let treasury_copay_floor_lt = (treasury_lt * solvency_frac).round().max(250.0);
    let treasury_copay_max_lt = (treasury_lt - treasury_copay_floor_lt).max(0.0).floor();
    let treasury_copay_eligible = player_is_member
        && sect_active
        && !player_expelled
        && !player_standing.is_some_and(|st| st <= mcfg.hostile_threshold)
        && !treasury_copay_used
        && treasury_copay_max_lt > 0.0
        && matches!(
            sim_world::sects::succession::canonical_ladder_rank(p_rank),
            "truong_lao" | "tong_chu"
        );

    // T-066: authoritative F11 join eligibility + true seated sect at player's location.
    let join_eligibility = player_pid.map(|pid| {
        let e = sim_world::sects::members::evaluate_sect_join_eligibility(db, &mcfg, sid, pid);
        SectJoinEligibilityDto {
            can_join: e.can_join,
            at_seat_or_hall: e.at_seat_or_hall,
            sect_active: e.sect_active,
            realm_ok: e.realm_ok,
            standing_ok: e.standing_ok,
            root_ok: e.root_ok,
            recruit_line: e.recruit_line,
            reasons: e.reasons.into_iter().map(str::to_owned).collect(),
        }
    });
    let (seated_at_player_loc_sect_id, seated_at_player_loc_sect_name) =
        resolve_seated_sect_at_player_location(player_rec, db);

    let openness_dial = levers
        .iter()
        .find(|l| l.id == "openness")
        .map(|l| l.value.round() as i32)
        .or_else(|| {
            sect.dials
                .as_ref()
                .and_then(|d| d.get("openness"))
                .and_then(Value::as_i64)
                .map(|v| v as i32)
        });
    let status = if !sect_active {
        sect.status
            .clone()
            .filter(|s| s != "active")
            .or_else(|| sect.state.clone().filter(|s| s != "active"))
            .unwrap_or_else(|| "fallen".to_owned())
    } else {
        "active".to_owned()
    };
    let access_status = Some(
        if !sect_active {
            "fallen"
        } else if player_expelled {
            "expelled"
        } else if player_standing.is_some_and(|st| st <= mcfg.hostile_threshold) {
            "hostile"
        } else if !player_is_member && openness_dial.is_some_and(|d| d <= 0) {
            "closed"
        } else {
            "open"
        }
        .to_owned(),
    );

    Some(SectView {
        sect_id: sect.id.clone(),
        key: sect.key.clone(),
        name: sect.name.clone(),
        sect_kind: sect.kind.clone().unwrap_or_else(|| "minor".to_owned()),
        status,
        alignment: sect
            .alignment
            .clone()
            .unwrap_or_else(|| "neutral".to_owned()),
        leader_id: sect.leader_id.clone(),
        leader_name,
        hq_place_id: sect.hq_place_id.clone(),
        treasury_lt,
        gross_income_lt: sect.gross_income.unwrap_or(0.0),
        member_count: len_u32(members.len()),
        capacity: sect.capacity.unwrap_or(0.0),
        hegemony_rank: sect.hegemony_rank.filter(|&r| r > 0 && r < 99).unwrap_or(0) as i32,
        diplomacy,
        members,
        works,
        levers,
        player_is_member,
        treasury_shop,
        player_expelled,
        player_contribution: standing_rec.map(|s| s.contribution),
        player_standing,
        pinned_wonder_id,
        pinned_work_key,
        pinnable_wonders,
        founded_year: sect.founded_year.map(|y| y as i32),
        holds_count,
        seat_facilities,
        war_weariness: sect
            .extras
            .get("war_weariness")
            .and_then(Value::as_f64)
            .unwrap_or(0.0),
        compact_breach: sect
            .compact_breach
            .or_else(|| sect.extras.get("compact_breach").and_then(Value::as_f64)),
        beast_hall_price_lt,
        beast_hall_min_standing,
        talisman_hall_level,
        enforcement_warning,
        enforcement_warning_count,
        atonement_cooldown_left,
        atonement_stone_cost,
        yearly_stipend_lt,
        yearly_stipend_cp,
        treasury_copay_eligible,
        treasury_copay_used,
        treasury_copay_floor_lt,
        stipend_rank_mult,
        lever_stone_cost: lever_costs.stone_cost,
        lever_contrib_cost: lever_costs.contrib_cost,
        treasury_copay_share,
        treasury_copay_max_lt,
        leader_rating,
        leader_raw_elo,
        leader_realm_index,
        join_eligibility,
        seated_at_player_loc_sect_id,
        seated_at_player_loc_sect_name,
        openness_dial,
        access_status,
    })
}

fn normalize_pinned_work_key(raw: &str) -> String {
    let trimmed = raw.trim();
    let parts: Vec<&str> = trimmed.split([':', '|']).collect();
    match parts.as_slice() {
        [prov, kind, idx] if idx.parse::<usize>().is_ok() => format!("{prov}:{kind}"),
        [prov, kind] if trimmed.contains('|') => format!("{prov}:{kind}"),
        _ => trimmed.to_owned(),
    }
}

fn resolve_seated_sect_at_player_location(
    player: Option<&sim_data::PersonRecord>,
    db: &WorldDb,
) -> (Option<String>, Option<String>) {
    let Some(loc) = player
        .and_then(|p| p.location_id.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
    else {
        return (None, None);
    };
    let mut best: Option<(bool, u32, String, String)> = None;
    for (other_sid, other) in db.sects.iter() {
        if !sim_world::sects::is_sect_active(other)
            || !sim_world::sects::members::is_at_sect_seat_or_hall(db, other_sid, loc)
        {
            continue;
        }
        let is_hq = other.hq_place_id.as_deref() == Some(loc);
        let rank_key = (!is_hq, other_sid.get());
        let replace = best
            .as_ref()
            .is_none_or(|(b_not_hq, b_id, _, _)| rank_key < (*b_not_hq, *b_id));
        if replace {
            best = Some((
                !is_hq,
                other_sid.get(),
                other.id.clone(),
                other.name.clone(),
            ));
        }
    }
    match best {
        Some((_, _, id, name)) => (Some(id), Some(name)),
        None => (None, None),
    }
}
