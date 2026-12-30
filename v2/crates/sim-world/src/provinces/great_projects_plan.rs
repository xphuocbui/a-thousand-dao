//! Great Project paying-sect resolution, Stage-6 allocation planning/crediting, and disaster shock
//! mitigation (`province_shock_mult`).
//!
//! Extracted from `great_projects.rs` (`Wave 13` LOC split + `RC6-03-P1-07` / `RC6-03-P2-11`).

use serde_json::Value;
use sim_core::{PersonId, PlaceId, ProvinceId, RegionId, SectId, gmath};
use sim_data::{DataVal, GameData, GreatProjectRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use super::great_projects::{
    STANDING_DAMAGED, STANDING_INTACT, STANDING_UNBUILT, STANDING_UNPAID, cached_kind_spec,
    cached_kind_spec_ref, effective_stage, great_project_config, h_red, project_kind_def,
};
use super::great_projects_sim::sect_at_war;

/// Output of Stage-6 sect great-project allocation planning.
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct ProjectAllocPlan {
    /// Total investment track diverted to great projects (`npc_alloc`).
    pub npc_alloc: f64,
    /// Cash share burned under `MoneyCause::BurnGreatProject`.
    pub gp_cash: f64,
}

/// Reads the personal own-ground owner ID of `rec`, preferring typed `owner_player_id`
/// and falling back to legacy `extras["owner_player_id" | "owner_person_id" | "owner_id"]`.
#[must_use]
pub fn rec_owner_player_id(rec: &GreatProjectRecord) -> Option<&str> {
    rec.owner_player_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            rec.extras
                .get("owner_player_id")
                .or_else(|| rec.extras.get("owner_person_id"))
                .or_else(|| rec.extras.get("owner_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
}

/// Returns `true` when `rec` is a fully decayed unbuilt idle shell (`stage <= 0`,
/// `standing_state == "unbuilt"`, `work_phase == "idle"`) that no longer occupies its site
/// or blocks commissioning a fresh personal monument (`RC-W5AR5-07`).
#[must_use]
pub fn is_decayed_unbuilt_idle(rec: &GreatProjectRecord) -> bool {
    rec.stage <= 0 && rec.standing_state == STANDING_UNBUILT && rec.work_phase == "idle"
}

/// Resolves the active paying sect for `rec` matching v1 `great_projects_catalog.gd:gp_holder`
/// (`RC6-03-P1-07`):
/// 1. Own-ground player monument (`owner_player_id` set & `place.sect_id` empty) -> `None`.
/// 2. Wilderness province with unheld place (`place.holder` empty) -> `None`.
/// 3. Active sect from `place.sect_id` -> `place.holder` -> province seat (`seat_place` or
///    `minor_seat`/`great_seat` in `prov.places`) -> `region.holder`.
/// 4. Never falls back to deposed `founder_sect_id`.
#[must_use]
pub fn paying_sect(db: &WorldDb, rec: &GreatProjectRecord) -> Option<SectId> {
    let place = parse_prefixed_id::<PlaceId>("l", &rec.place_id).and_then(|pl| db.places.get(pl));
    let owner_pid = rec_owner_player_id(rec);
    let place_sect_id = place
        .and_then(|p| p.sect_id.as_deref())
        .filter(|s| !s.is_empty());
    if owner_pid.is_some() && place_sect_id.is_none() {
        return None;
    }

    let prov_id_str = if !rec.province_id.is_empty() {
        Some(rec.province_id.as_str())
    } else {
        place.and_then(|p| p.province_id.as_deref())
    };
    let prov = prov_id_str
        .and_then(|v| parse_prefixed_id::<ProvinceId>("v", v))
        .and_then(|vid| db.provinces.get(vid));
    let place_holder = place
        .and_then(|p| p.holder.as_ref())
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());

    let is_wilderness = prov.is_some_and(|pv| pv.kind.as_deref() == Some("wilderness"))
        || place.is_some_and(|pl| pl.kind.as_deref() == Some("wilderness"));
    if is_wilderness && place_holder.is_none() {
        return None;
    }

    let active_sect = |raw: &str| {
        raw.parse::<SectId>().ok().filter(|&sid| {
            db.sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
        })
    };

    if let Some(sid) = place_sect_id.and_then(active_sect) {
        return Some(sid);
    }
    if let Some(sid) = place_holder.and_then(active_sect) {
        return Some(sid);
    }

    if let Some(pv) = prov {
        let direct_seat = pv
            .seat_place
            .as_deref()
            .and_then(|sp| parse_prefixed_id::<PlaceId>("l", sp))
            .and_then(|pl_id| db.places.get(pl_id))
            .and_then(|pl| {
                pl.sect_id
                    .as_deref()
                    .filter(|s| !s.is_empty())
                    .or_else(|| pl.holder.as_ref().and_then(Value::as_str))
            })
            .and_then(active_sect);
        if direct_seat.is_some() {
            return direct_seat;
        }
        let scan_seat = pv.places.iter().find_map(|pl_s| {
            let pl = db.places.get(parse_prefixed_id::<PlaceId>("l", pl_s)?)?;
            if !matches!(pl.kind.as_deref(), Some("minor_seat" | "great_seat")) {
                return None;
            }
            let raw = pl
                .sect_id
                .as_deref()
                .filter(|s| !s.is_empty())
                .or_else(|| pl.holder.as_ref().and_then(Value::as_str))?;
            active_sect(raw)
        });
        if scan_seat.is_some() {
            return scan_seat;
        }
    }

    let reg_id_str = prov
        .map(|pv| pv.region_id.as_str())
        .filter(|s| !s.is_empty())
        .or_else(|| place.and_then(|p| p.region_id.as_deref()));
    reg_id_str
        .and_then(|r| r.parse::<RegionId>().ok())
        .and_then(|rid| db.regions.get(rid))
        .and_then(|r| r.holder.as_ref())
        .and_then(Value::as_str)
        .and_then(active_sect)
}

/// Stones still missing from the current work order (`0` when nothing is owed).
#[must_use]
pub fn funding_need(rec: &GreatProjectRecord) -> f64 {
    let need = rec.target_cost - rec.pool_lt;
    if rec.work_phase == "completed"
        || rec.standing_state == STANDING_UNPAID
        || rec.target_cost <= 0.0
        || need < 1.0
    {
        0.0
    } else {
        need
    }
}

/// Plans Stage-6 great-project allocation for `sect_id` in whole stones (v1 Formula F3), bounded by
/// `track_budget` and `cash_burned`. Rejects sects at war via BOTH `wars` and `relation` (`RC6-03-P2-11`).
#[must_use]
pub fn plan_sect_allocation(
    db: &WorldDb,
    sect_id: SectId,
    track_budget: f64,
    cash_burned: f64,
    goods_frac: f64,
) -> ProjectAllocPlan {
    if track_budget <= 0.0 || cash_burned <= 0.0 || db.great_projects.is_empty() {
        return ProjectAllocPlan::default();
    }
    if db.sects.get(sect_id).is_some_and(|s| {
        s.status.as_deref() != Some("active")
            || matches!(s.state.as_deref(), Some("strained" | "collapsing"))
    }) || sect_at_war(db, sect_id)
    {
        return ProjectAllocPlan::default();
    }
    let cap_frac = great_project_config().constants.sect_alloc_cap_frac;
    let need: f64 = db
        .great_projects
        .iter()
        .filter(|(_, rec)| rec.work_phase != "idle" && paying_sect(db, rec) == Some(sect_id))
        .map(|(_, rec)| gmath::ceil(funding_need(rec)))
        .sum();
    if need <= 0.0 {
        return ProjectAllocPlan::default();
    }
    let cash_frac = (1.0 - goods_frac).max(1e-9);
    let funded_track = track_budget.min(cash_burned / cash_frac);
    let raw = need.min(gmath::floor(cap_frac * funded_track));
    if raw <= 0.0 {
        return ProjectAllocPlan::default();
    }
    let gp_cash = gmath::floor(raw * cash_frac + 0.5).min(gmath::floor(cash_burned));
    let npc_alloc = raw.min(gmath::floor(gp_cash / cash_frac + 1e-9));
    ProjectAllocPlan { npc_alloc, gp_cash }
}

/// Credits a Stage-6 allocation (cash and goods together) to the projects `sect_id` pays for:
/// opened orders first, each only up to what it still needs, the rest spilling to the next.
pub fn credit_sect_allocation(db: &mut WorldDb, sect_id: SectId, amount: f64) {
    if !amount.is_finite() || amount <= 0.0 || db.great_projects.is_empty() {
        return;
    }
    let mut keys: Vec<String> = db
        .great_projects
        .iter()
        .filter(|(_, rec)| {
            rec.work_phase != "idle"
                && funding_need(rec) > 0.0
                && paying_sect(db, rec) == Some(sect_id)
        })
        .map(|(k, _)| k.clone())
        .collect();
    keys.sort();
    let mut rem = amount;
    for key in keys {
        if rem <= 1e-6 {
            break;
        }
        if let Some(rec) = db.great_projects.get_mut(&key) {
            rem -= add_funds(rec, rem);
        }
    }
}

/// Adds up to `amount` to the current work order and returns what was used. An order within one
/// stone of its target is funded: it starts building, or completes at once when the record has no
/// work order (older saves).
pub(crate) fn add_funds(rec: &mut GreatProjectRecord, amount: f64) -> f64 {
    let put = amount
        .min((rec.target_cost - rec.pool_lt).max(0.0))
        .max(0.0);
    rec.pool_lt += put;
    if rec.target_cost > 0.0 && rec.target_cost - rec.pool_lt < 1.0 {
        if (rec.work_mode.is_empty() || rec.work_mode == "none")
            && rec.standing_state != STANDING_DAMAGED
        {
            super::great_projects_sim::finish_stage(rec);
        } else if rec.work_phase != "building" || rec.seasons_left <= 0 {
            rec.work_phase = "building".to_owned();
            rec.seasons_left = super::great_projects_sim::work_seasons(rec);
        }
    }
    put
}

/// SSOT (`IC-W14-M2-06`): true iff `rec` is intact, undamaged, and has completed all authored stages.
#[must_use]
pub fn is_gp_complete_active(rec: &GreatProjectRecord) -> bool {
    let max_s = cached_kind_spec(&rec.kind).max_stages;
    max_s > 0
        && rec.standing_state == STANDING_INTACT
        && rec.damaged_stage == 0
        && rec.stage >= max_s
}

fn is_gp_patron(rec: &GreatProjectRecord, actor_str: &str) -> bool {
    rec.patron_ids
        .as_ref()
        .or_else(|| rec.extras.get("patron_ids"))
        .and_then(Value::as_object)
        .and_then(|m| m.get(actor_str))
        .and_then(Value::as_bool)
        .unwrap_or(false)
}

fn explicit_public_access(rec: &GreatProjectRecord) -> Option<bool> {
    rec.extras
        .get("public_access")
        .or_else(|| rec.extras.get("access_open"))
        .and_then(Value::as_bool)
}

/// SSOT Formula F5 access gate (`IC-W14-M2-06`, `T-044`, matching `great_projects_sim.gd:1350-1415`).
/// Honors `public_access` toggles on both own-ground and sect monuments:
/// - Own-ground monuments default private (`not_owner`) unless `public_access == true` (toll-gated).
/// - Sect monuments reject non-member/non-patron outsiders when `public_access == false` or
///   when `openness <= 0` without an explicit `public_access == true` override.
pub fn check_gp_access(
    db: &WorldDb,
    rec: &GreatProjectRecord,
    actor_id: PersonId,
) -> Result<(), &'static str> {
    if rec.standing_state == STANDING_UNPAID {
        return Err("monument_unpaid");
    }
    if !is_gp_complete_active(rec) {
        return Err("monument_incomplete");
    }
    let pub_opt = explicit_public_access(rec);
    let place_sect_id = parse_prefixed_id::<PlaceId>("l", &rec.place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.sect_id.as_deref())
        .filter(|s| !s.is_empty());
    if let Some(owner_s) = rec_owner_player_id(rec)
        && place_sect_id.is_none()
    {
        if db.people.get(actor_id).is_some_and(|p| p.id == owner_s) {
            return Ok(());
        }
        return if pub_opt == Some(true) {
            Ok(())
        } else {
            Err("not_owner")
        };
    }
    let Some(h_sid) = paying_sect(db, rec) else {
        return if pub_opt == Some(false) {
            Err("sect_closed")
        } else {
            Ok(())
        };
    };
    let Some(sect) = db.sects.get(h_sid) else {
        return Ok(());
    };
    let holder_s = h_sid.to_string();
    let actor = db.people.get(actor_id);
    let actor_str = actor_id.to_string();
    let o_dial = sect
        .dials
        .as_ref()
        .and_then(|d| d.get("openness"))
        .and_then(Value::as_i64)
        .unwrap_or(2);
    let standing = db
        .standing
        .get(&format!("{holder_s}:{actor_str}"))
        .map_or(0.0, |s| s.standing.clamp(-100.0, 100.0));
    let c = &great_project_config().constants;
    let at_war = actor
        .and_then(|p| p.sect_id.as_deref())
        .is_some_and(|ps| crate::economy::sects_at_war(db, ps, &holder_s));
    if standing <= c.hostile_threshold || at_war {
        return Err("hostile_or_war");
    }
    let lord_id = sect.lord_id.as_deref().unwrap_or("");
    let is_member_or_lord = actor.and_then(|p| p.sect_id.as_deref()).is_some_and(|ps| {
        !ps.is_empty() && (ps == holder_s || (!lord_id.is_empty() && ps == lord_id))
    });
    if is_member_or_lord || is_gp_patron(rec, &actor_str) {
        return Ok(());
    }
    if pub_opt == Some(false) || (o_dial <= 0 && pub_opt != Some(true)) {
        return Err("sect_closed");
    }
    Ok(())
}

/// SSOT Formula F5 per-use perk fee (`IC-W14-M2-06`, `T-044`, matching `great_projects_sim.gd:1395-1430`
/// and `great_projects_perks.gd:1597`): scales `fee_base` (or explicit `public_toll_lt`) by realm
/// `[1, 5, 30, 150, 750]`, sect openness, and standing discount (returning `0` for free tiers:
/// owner, host/lord member, patron, honored standing >= 75, or passive `fee_base == 0`).
#[must_use]
pub fn compute_gp_use_fee(
    db: &WorldDb,
    gd: Option<&GameData>,
    rec: &GreatProjectRecord,
    actor_id: PersonId,
) -> i64 {
    let pub_opt = explicit_public_access(rec);
    let c = &great_project_config().constants;
    let actor = db.people.get(actor_id);
    let actor_str = actor_id.to_string();
    let realm_idx = actor.map_or(0, |p| p.realm_index.max(0) as usize);
    let r_scale = gd
        .and_then(|g| g.great_projects.constants.get("realm_fee_scale"))
        .and_then(|dv| match dv {
            DataVal::List(v) if !v.is_empty() => {
                v.get(realm_idx.min(v.len() - 1)).and_then(DataVal::as_f64)
            }
            _ => None,
        })
        .unwrap_or_else(|| {
            if c.realm_fee_scale.is_empty() {
                1.0
            } else {
                c.realm_fee_scale[realm_idx.min(c.realm_fee_scale.len() - 1)]
            }
        });
    let explicit_toll = rec
        .extras
        .get("public_toll_lt")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0);
    let base_fee_from_spec = || {
        explicit_toll.unwrap_or_else(|| {
            gd.and_then(|g| project_kind_def(g, &rec.kind))
                .and_then(|d| d.fields.get("fee_base"))
                .and_then(DataVal::as_f64)
                .unwrap_or_else(|| {
                    let spec_fee = cached_kind_spec(&rec.kind).fee_base;
                    if spec_fee > 0.0 {
                        spec_fee
                    } else {
                        rec.extras
                            .get("use_fee")
                            .and_then(Value::as_f64)
                            .unwrap_or(0.0)
                    }
                })
        })
    };
    let place_sect_id = parse_prefixed_id::<PlaceId>("l", &rec.place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.sect_id.as_deref())
        .filter(|s| !s.is_empty());
    if let Some(owner_s) = rec_owner_player_id(rec)
        && place_sect_id.is_none()
    {
        if actor.is_some_and(|p| p.id == owner_s) || is_gp_patron(rec, &actor_str) {
            return 0;
        }
        if pub_opt != Some(true) {
            return 0;
        }
        let own_base = base_fee_from_spec();
        let eff_base = if own_base > 0.0 { own_base } else { 10.0 };
        return gmath::floori(eff_base * r_scale + 0.5).max(1);
    }
    let Some(h_sid) = paying_sect(db, rec) else {
        return 0;
    };
    let Some(sect) = db.sects.get(h_sid) else {
        return 0;
    };
    let holder_s = h_sid.to_string();
    let lord_id = sect.lord_id.as_deref().unwrap_or("");
    let is_member_or_lord = actor.and_then(|p| p.sect_id.as_deref()).is_some_and(|ps| {
        !ps.is_empty() && (ps == holder_s || (!lord_id.is_empty() && ps == lord_id))
    });
    if is_member_or_lord || is_gp_patron(rec, &actor_str) {
        return 0;
    }
    let standing = db
        .standing
        .get(&format!("{holder_s}:{actor_str}"))
        .map_or(0.0, |s| s.standing.clamp(-100.0, 100.0));
    let honored = gd
        .and_then(|g| g.great_projects.constants.get("honored_standing"))
        .and_then(DataVal::as_f64)
        .unwrap_or(c.honored_standing);
    if standing >= honored {
        return 0;
    }
    let fee_base = base_fee_from_spec();
    if fee_base <= 0.0 {
        return 0;
    }
    let o_dial = sect
        .dials
        .as_ref()
        .and_then(|d| d.get("openness"))
        .and_then(Value::as_i64)
        .unwrap_or(2);
    let o_idx = o_dial.clamp(1, 4) as usize;
    let o_mult = gd
        .and_then(|g| g.great_projects.constants.get("openness_fee_mult"))
        .and_then(|dv| match dv {
            DataVal::List(v) if v.len() > 1 => {
                v.get(o_idx.min(v.len() - 1)).and_then(DataVal::as_f64)
            }
            _ => None,
        })
        .unwrap_or_else(|| {
            if c.openness_fee_mult.len() > 1 {
                c.openness_fee_mult[o_idx.min(c.openness_fee_mult.len() - 1)]
            } else {
                1.5
            }
        });
    let friendly = gd
        .and_then(|g| g.great_projects.constants.get("friendly_standing"))
        .and_then(DataVal::as_f64)
        .unwrap_or(c.friendly_standing);
    let disc_friendly = gd
        .and_then(|g| g.great_projects.constants.get("standing_discount_friendly"))
        .and_then(DataVal::as_f64)
        .unwrap_or(c.standing_discount_friendly);
    let slope = gd
        .and_then(|g| g.great_projects.constants.get("standing_slope"))
        .and_then(DataVal::as_f64)
        .unwrap_or(c.standing_slope);
    let st_mult = if standing >= friendly {
        disc_friendly
    } else {
        1.0 - slope * standing
    };
    gmath::floori(fee_base * r_scale * o_mult * st_mult + 0.5).max(1)
}

/// Returns multiplicative disaster shock mitigation in `province_id` for `event_kind`
/// (`great_projects_perks.gd:597-605`, `RC6-03-P1-06`).
#[must_use]
pub fn province_shock_mult(db: &WorldDb, province_id: &str, event_kind: &str) -> f64 {
    if province_id.is_empty() || db.great_projects.is_empty() {
        return 1.0;
    }
    let mut best = 1.0_f64;
    if matches!(event_kind, "raid" | "beast_tide") {
        let spec = cached_kind_spec_ref("ho_thanh_dai_tran");
        let max_s = spec.map_or(5, |s| s.max_stages);
        let shock_c = spec
            .and_then(|s| s.per_stage.get("shock_c").copied())
            .unwrap_or(0.25);
        for (_, rec) in db.great_projects.iter() {
            if rec.province_id != province_id || rec.kind != "ho_thanh_dai_tran" {
                continue;
            }
            let s_eff = effective_stage(rec);
            if s_eff <= 0 {
                continue;
            }
            let r_eff = if rec.standing_state == STANDING_INTACT && s_eff >= max_s {
                rec.refinement.max(0)
            } else {
                0
            };
            let m = h_red((s_eff as f64) + gmath::ln(1.0 + (r_eff as f64)), shock_c);
            if m < best {
                best = m;
            }
        }
    } else if event_kind == "blight" {
        let spec = cached_kind_spec_ref("linh_dien");
        let max_s = spec.map_or(5, |s| s.max_stages);
        let blight_c = spec
            .and_then(|s| s.perk.as_ref())
            .and_then(|dv| dv.get("blight_c"))
            .and_then(sim_data::DataVal::as_f64)
            .unwrap_or(0.40);
        for (_, rec) in db.great_projects.iter() {
            if rec.province_id != province_id
                || rec.kind != "linh_dien"
                || rec.standing_state != STANDING_INTACT
            {
                continue;
            }
            let s_eff = effective_stage(rec);
            if s_eff < max_s {
                continue;
            }
            let m = h_red((1 + rec.refinement.max(0)) as f64, blight_c);
            if m < best {
                best = m;
            }
        }
    }
    best
}
