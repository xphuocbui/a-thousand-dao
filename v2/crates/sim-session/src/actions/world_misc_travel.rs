//! Travel blink/teleport and great-project commissioning/access ops split from `world_misc_ops.rs`.

use serde_json::Value;
use sim_api::Reply;
use sim_core::{IdKey, PersonId};
use sim_data::DataVal;
use sim_state::{Holder, MoneyCause};
use sim_world::provinces::cave_abode::home_array_density;
use sim_world::provinces::great_projects::{
    STANDING_UNBUILT, is_decayed_unbuilt_idle, paying_sect, rec_owner_player_id, stage_upgrade_cost,
};

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_place_id, parse_sect_id,
};
use crate::ticker::helpers::mark_person_visited_and_known;

#[path = "world_misc_search.rs"]
mod world_misc_search;
pub(super) use world_misc_search::{op_scavenge_ruin_impl, op_search_impl};

use super::relocate_owned_beasts;

const FALLBACK_GP_KINDS: &[&str] = &[
    "tu_linh_dai_tran",
    "linh_mach_cu",
    "linh_dien",
    "thien_the",
    "thuong_hoi_quan",
    "hai_de",
    "ho_thanh_dai_tran",
    "tang_kinh_cac",
    "dan_lo",
    "tinh_that",
];

pub(super) fn op_blink(pid: PersonId, target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some((has_cap21, blink_yr, cur_loc, is_visited)) = ctx.db.people.get(pid).map(|p| {
        let dest_s = target_id.map(str::trim).unwrap_or("");
        let visited = match p.visited.as_ref() {
            Some(Value::Object(m)) => m.contains_key(dest_s),
            Some(Value::Array(a)) => a.iter().any(|v| v.as_str() == Some(dest_s)),
            _ => false,
        };
        (
            sim_rules::dao::person_capabilities(p).contains(&21),
            p.blink_year,
            p.location_id.clone().unwrap_or_default(),
            visited,
        )
    }) else {
        return err("no_player", "character missing");
    };
    if !has_cap21 {
        return err("no_blink_mark", "You hold no Blink Mark.");
    }
    if blink_yr == Some(i64::from(ctx.year)) {
        return err("blink_cooldown", "The mark has not recovered this year.");
    }
    let dest_s = target_id.map(str::trim).unwrap_or("");
    let Some(lid) = parse_place_id(dest_s).filter(|&l| ctx.db.places.get(l).is_some()) else {
        return err("invalid_place", "Unknown blink destination.");
    };
    if dest_s == cur_loc {
        return err("already_there", "You are already at that location.");
    }
    if !is_visited {
        return err("not_visited", format!("You have not been to {dest_s}."));
    }
    if let Err(r) = check_season_budget(ctx, pid, 0.0) {
        return *r;
    }
    let _ = ctx.db.set_person_location(pid, Some(lid));
    relocate_owned_beasts(ctx, pid, lid);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.blink_year = Some(i64::from(ctx.year));
        p.extras.shift_remove("travel_job");
    }
    mark_person_visited_and_known(ctx.db, ctx.session, pid, dest_s);
    let _ = sim_story::quests::stages::on_arrive_place(ctx.db, pid, dest_s);
    crate::actions::story::refresh_local_quest_board(
        ctx.db,
        ctx.game_data,
        pid,
        dest_s,
        ctx.seed,
        ctx.abs_season(),
    );
    ack("blink", format!("blinked to l{}", lid.get()))
}

/// Returns `true` when `pl` carries a teleport array in either v1 (`Value::Bool(true)`) or
/// v2 (`{"teleport": true}`) schema (`RC16-5A-09`, `game_session.gd:3478`).
pub(crate) fn place_has_teleport_array(pl: &sim_data::PlaceRecord) -> bool {
    pl.array.as_ref().is_some_and(|v| {
        v.as_bool() == Some(true) || v.get("teleport").and_then(Value::as_bool) == Some(true)
    })
}

pub(super) fn op_teleport(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(dest_lid) = target_id
        .and_then(parse_place_id)
        .filter(|&l| ctx.db.places.get(l).is_some())
    else {
        return err("invalid_place", "Unknown teleport destination.");
    };
    let Some(cur_lid) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
    else {
        return err("no_location", "No current location.");
    };
    if cur_lid == dest_lid {
        return err("already_there", "You are already at that array.");
    }
    // RC16-5A-09: never allow teleporting directly into an undiscovered `hidden: true` place.
    let dest_visible = ctx.db.places.get(dest_lid).is_some_and(|pl| {
        crate::views::is_place_visible(pl, Some(ctx.session), ctx.db, *ctx.observer_mode)
    });
    if !dest_visible {
        return err(
            "place_not_visible",
            "Cannot teleport to an undiscovered location.",
        );
    }
    let has_arr = |l| ctx.db.places.get(l).is_some_and(place_has_teleport_array);
    if !has_arr(cur_lid) || !has_arr(dest_lid) {
        return err(
            "no_teleport_array",
            "A jump needs a teleport array here and at the destination.",
        );
    }
    let tile_of = |l| {
        ctx.db
            .places
            .get(l)
            .and_then(|pl| pl.tile.as_ref()?.as_array())
            .map(|a| {
                (
                    a.first()
                        .and_then(crate::actions::value_to_tile_i32)
                        .unwrap_or(0),
                    a.get(1)
                        .and_then(crate::actions::value_to_tile_i32)
                        .unwrap_or(0),
                )
            })
            .unwrap_or((0, 0))
    };
    let (ax, ay) = tile_of(cur_lid);
    let (bx, by) = tile_of(dest_lid);
    let dist = (ax - bx).abs().max((ay - by).abs()) as f64;
    let (realm_idx, p_sect) = ctx.db.people.get(pid).map_or((0_usize, None), |p| {
        (p.realm_index.clamp(0, 4) as usize, p.sect_id.clone())
    });
    let tp_cfg = ctx
        .game_data
        .and_then(|gd| gd.travel_rules.config.get("teleport"));
    let base_frac = tp_cfg
        .and_then(|t| t.get("fee_base_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    let per_tile = tp_cfg
        .and_then(|t| t.get("fee_per_tile_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0005);
    let max_frac = tp_cfg
        .and_then(|t| t.get("fee_frac_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.30);
    let owner_mult = tp_cfg
        .and_then(|t| t.get("owner_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let jump_s = tp_cfg
        .and_then(|t| t.get("jump_seasons"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    // RC5A-P3-02: Only apply `owner_mult` discount when caller actually belongs to the owning sect/owner.
    let pid_str = pid.to_string();
    let is_array_owner = ctx.db.places.get(cur_lid).is_some_and(|pl| {
        let place_holder = pl
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| pl.sect_id.as_deref().filter(|s| !s.is_empty()));
        let region_holder = pl
            .region_id
            .as_deref()
            .and_then(|r| r.parse::<sim_core::RegionId>().ok())
            .and_then(|rid| ctx.db.regions.get(rid))
            .and_then(|r| r.holder.as_ref())
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty());
        let owner_key = pl.owner_key.as_ref().and_then(Value::as_str);
        owner_key == Some(pid_str.as_str())
            || p_sect.as_deref().is_some_and(|ps| {
                !ps.is_empty() && (place_holder == Some(ps) || region_holder == Some(ps))
            })
    });
    let eff_owner_mult = if is_array_owner { owner_mult } else { 1.0 };
    let lt_max = ctx
        .game_data
        .and_then(|gd| {
            gd.realms
                .iter()
                .nth(realm_idx)
                .and_then(|(_, _, rdef)| gd.events_budgets.per_realm.get(&rdef.id))
                .or_else(|| gd.events_budgets.per_realm.get(&realm_idx.to_string()))
                .and_then(|m| m.get("linh_thach_max"))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or([80.0, 600.0, 5_000.0, 40_000.0, 300_000.0][realm_idx]);
    let fee = (lt_max * (base_frac + per_tile * dist).min(max_frac) * eff_owner_mult)
        .round()
        .max(1.0);
    let next_season = match check_season_budget(ctx, pid, jump_s) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) < fee {
        return err(
            "insufficient_stones",
            format!("The array keepers ask {fee:.0} LT for this jump."),
        );
    }
    // RC15-5A-56: part of the fee is burned as focus fuel, the rest goes to the array's keeper.
    let keeper = ctx
        .db
        .places
        .get(cur_lid)
        .and_then(|pl| pl.holder.as_ref()?.as_str())
        .and_then(parse_sect_id)
        .filter(|&s| ctx.db.sects.get(s).is_some());
    let burned = if keeper.is_some() {
        let f_burn = ctx
            .game_data
            .map_or(0.5, |gd| {
                sim_world::economy::economy_config_from_gd(gd).money.f_burn
            })
            .clamp(0.0, 1.0);
        (fee * f_burn).round()
    } else {
        fee
    };
    if burned > 0.0
        && let Err(e) = ctx.db.ledger.burn(
            &payer,
            burned,
            &MoneyCause::Custom("teleport_fee".to_owned()),
        )
    {
        return err("ledger_error", e.to_string());
    }
    if let Some(sid) = keeper
        && fee - burned > 0.0
        && let Err(e) = ctx.db.ledger.transfer(
            &payer,
            &Holder::Sect(sid),
            fee - burned,
            &MoneyCause::Moved("teleport_fee".to_owned()),
        )
    {
        return err("ledger_error", e.to_string());
    }
    let _ = ctx.db.set_person_location(pid, Some(dest_lid));
    relocate_owned_beasts(ctx, pid, dest_lid);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.shift_remove("travel_job");
    }
    let dest_key = format!("l{}", dest_lid.get());
    mark_person_visited_and_known(ctx.db, ctx.session, pid, &dest_key);
    commit_season_budget(ctx, pid, next_season);
    let _ = sim_story::quests::stages::on_arrive_place(ctx.db, pid, &dest_key);
    crate::actions::story::refresh_local_quest_board(
        ctx.db,
        ctx.game_data,
        pid,
        &dest_key,
        ctx.seed,
        ctx.abs_season(),
    );
    ack(
        "teleport",
        format!("teleported to l{} (paid {fee:.0} LT)", dest_lid.get()),
    )
}

pub(super) fn op_commission_gp(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (min_grade, min_density) = ctx.game_data.map_or((4_i64, 1.5_f64), |gd| {
        (
            gd.great_projects
                .constants
                .get("abode_min_grade")
                .and_then(DataVal::as_i64)
                .unwrap_or(4),
            gd.great_projects
                .constants
                .get("abode_min_density")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.5),
        )
    });
    let Some((person_grade, home_id, cur_loc)) = ctx.db.people.get(pid).map(|p| {
        (
            p.abode_grade,
            p.home_id.clone().unwrap_or_default(),
            p.location_id.clone().unwrap_or_default(),
        )
    }) else {
        return err("no_player", "character missing");
    };
    let place_id = target_id
        .map(str::trim)
        .filter(|s| parse_place_id(s).is_some())
        .map(str::to_owned)
        .unwrap_or_else(|| home_id.clone());
    let home_place_opt = parse_place_id(&home_id).and_then(|l| ctx.db.places.get(l));
    let abode_grade = home_place_opt
        .and_then(|pl| pl.qi.as_ref()?.get("abode")?.get("grade")?.as_i64())
        .unwrap_or(0)
        .max(person_grade.unwrap_or(0));
    if abode_grade < min_grade || home_id.is_empty() {
        return err(
            "abode_requirements_not_met",
            format!("Requires Cave Abode grade >= {min_grade}."),
        );
    }
    if place_id != home_id || cur_loc != home_id {
        return err(
            "not_at_home",
            "Personal great projects must be commissioned at your own abode while present there.",
        );
    }
    let Some(home_place) = parse_place_id(&place_id).and_then(|l| ctx.db.places.get(l)) else {
        return err(
            "invalid_place",
            "Valid place_id required for a great project.",
        );
    };
    // T-046: personal monuments may only be commissioned on an owned cave abode, never a rented residence.
    if home_place
        .kind
        .as_deref()
        .is_some_and(|k| !k.is_empty() && k != "abode")
    {
        return err(
            "abode_requirements_not_met",
            "Personal great projects can only be commissioned at your own Cave Abode.",
        );
    }
    let pid_str = pid.to_string();
    // RC-W5AR5-07: scope active personal monument check to `home_id` and ignore decayed unbuilt idle shells.
    if ctx.db.great_projects.values().any(|rec| {
        rec_owner_player_id(rec) == Some(pid_str.as_str())
            && !is_decayed_unbuilt_idle(rec)
            && (rec.place_id == home_id || rec.id == home_id)
    }) {
        return err(
            "project_exists",
            "You already own a personal great project.",
        );
    }
    let site_density = home_place
        .qi
        .as_ref()
        .and_then(|q| q.get("land_density"))
        .and_then(Value::as_f64)
        .or(home_place.density)
        .unwrap_or(0.0)
        + home_array_density(home_place);
    if site_density + 1e-9 < min_density {
        return err(
            "abode_requirements_not_met",
            format!("Abode density ({site_density:.2}) is below required {min_density:.2}."),
        );
    }
    let province_id = home_place.province_id.clone().unwrap_or_default();
    let continent_id = home_place.continent_id.unwrap_or(-1);
    if ctx
        .db
        .great_projects
        .get(&place_id)
        .is_some_and(|r| !is_decayed_unbuilt_idle(r))
    {
        return err(
            "project_exists",
            "A great project already occupies this site.",
        );
    }
    // RC5A-P1-08: Validate project kind against live `gd.great_projects.kinds` (all 10 real kinds,
    // rejecting the old 5 bogus hardcoded IDs).
    let kind = aux_id
        .or_else(|| target_id.filter(|s| parse_place_id(s.trim()).is_none()))
        .unwrap_or("tu_linh_dai_tran")
        .trim();
    let kind_valid = if let Some(gd) = ctx.game_data {
        !kind.is_empty() && gd.great_projects.kinds.get_by_key(kind).is_some()
    } else {
        FALLBACK_GP_KINDS.contains(&kind)
    };
    if !kind_valid {
        return err(
            "invalid_project_kind",
            format!("Unknown project kind '{kind}'."),
        );
    }
    let kind = kind.to_owned();
    let cost = ctx
        .game_data
        .map_or(15_000.0, |gd| stage_upgrade_cost(gd, &kind, 1));
    let down = (cost * 0.1).round().max(1.0);
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) < down {
        return err(
            "insufficient_stones",
            format!("Need {down:.0} LT down payment to commission {kind}."),
        );
    }
    if let Err(e) = ctx
        .db
        .ledger
        .burn(&payer, down, &MoneyCause::BurnGreatProject)
    {
        return err("ledger_error", e.to_string());
    }
    let mut gp_extras = sim_core::OrdMap::new();
    gp_extras.insert("public_access".to_owned(), Value::Bool(false));
    gp_extras.insert("access_open".to_owned(), Value::Bool(false));
    ctx.db.great_projects.insert(
        place_id.clone(),
        sim_data::GreatProjectRecord {
            id: place_id.clone(),
            place_id: place_id.clone(),
            province_id,
            continent_id,
            kind,
            stage: 0,
            damaged_stage: 0,
            refinement: 0,
            standing_state: STANDING_UNBUILT.to_owned(),
            work_phase: "funding".to_owned(),
            work_mode: "stage".to_owned(),
            founder_sect_id: None,
            owner_player_id: Some(pid.to_string()),
            target_cost: cost,
            pool_lt: down,
            extras: gp_extras,
            ..sim_data::GreatProjectRecord::default()
        },
    );
    ack(
        "commission_own_great_project",
        format!("commissioned great project at {place_id} (down {down:.0} LT)"),
    )
}

pub(super) fn op_toggle_gp_access(
    pid: PersonId,
    target_id: Option<&str>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let gp_key = target_id.map(str::trim).unwrap_or("");
    let p_str = pid.to_string();
    let (p_sect, p_sid, p_rank) = ctx
        .db
        .people
        .get(pid)
        .map_or((None, None, String::new()), |p| {
            (
                p.sect_id.clone(),
                p.parsed_sect_id(),
                p.sect_rank.clone().unwrap_or_default(),
            )
        });
    let is_sect_leader = matches!(
        p_rank.as_str(),
        "tong_chu" | "pho_tong_chu" | "thai_thuong" | "truong_lao"
    );
    let open = flag.unwrap_or(false);
    // RC5A-P1-09: Enforce project existence AND owner/sect-elder authorization symmetrically on BOTH
    // `open == true` AND `open == false` (never return fake `ack` on unauthorized `open == false`!).
    let Some((is_founder, is_sect_auth)) =
        ctx.db.great_projects.get(&gp_key.to_owned()).map(|rec| {
            let founder = rec_owner_player_id(rec) == Some(p_str.as_str())
                || rec.extras.get("founder_person_id").and_then(Value::as_str)
                    == Some(p_str.as_str());
            let holder_sid = paying_sect(ctx.db, rec);
            let founder_sect_match = rec
                .founder_sect_id
                .as_deref()
                .filter(|s| !s.is_empty())
                .is_some_and(|fs| p_sect.as_deref().filter(|s| !s.is_empty()) == Some(fs));
            let sect_auth = is_sect_leader
                && if let Some(h) = holder_sid {
                    Some(h) == p_sid
                } else {
                    founder_sect_match && rec_owner_player_id(rec).is_none()
                };
            (founder, sect_auth)
        })
    else {
        return err(
            "project_not_found",
            format!("No great project at '{gp_key}'."),
        );
    };
    if !is_founder && !is_sect_auth {
        return err(
            "forbidden",
            "Only the personal founder or owning sect elder may change access.",
        );
    }
    if let Some(rec) = ctx.db.great_projects.get_mut(&gp_key.to_owned()) {
        rec.extras
            .insert("public_access".to_owned(), Value::Bool(open));
        rec.extras
            .insert("access_open".to_owned(), Value::Bool(open));
    }
    ack(
        "toggle_great_project_access",
        format!("{gp_key}: public_access={open}"),
    )
}
