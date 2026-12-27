//! Opening a cave abode on a wilderness tile (`RC15-5A-28`, `RC16-5A-06`; `game_session.gd:3561-3700`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, PersonId, PlaceId, ProvinceId, RegionId};
use sim_data::{DataVal, PlaceRecord};
use sim_state::{MoneyCause, WorldDb};
use sim_world::provinces::cave_abode::leave_abode;

use crate::actions::{
    ActionCtx, ack, can_alloc_table_ids, check_season_budget, commit_season_budget, err,
    parse_place_id,
};

use super::abode_ops::on_player_leave_home_gp;
use super::{realm_lt_max_for, sync_person_home_works, try_burn_lt};

/// Person extra naming the whole travel seasons the host must still pass after `open_abode`.
pub(crate) const ABODE_TRIP_KEY: &str = "abode_trip_seasons";

/// Validated pre-travel plan for `open_abode` (`RC16-5A-06`): lets `host_commands.rs` step
/// `travel_seasons` BEFORE burning LT, vacating the old home, or creating the abode place.
#[derive(Debug, Clone)]
pub(crate) struct OpenAbodePlan {
    pub(crate) tx: i32,
    pub(crate) ty: i32,
    pub(crate) raw: String,
    pub(crate) near_reg: Option<String>,
    pub(crate) near_prov: Option<String>,
    pub(crate) real_density: f64,
    pub(crate) temp_c: f64,
    pub(crate) rain_mm: f64,
    pub(crate) qi_shares: Value,
    pub(crate) qi_variants: Value,
    pub(crate) cost: f64,
    pub(crate) travel_seasons: u32,
}

/// Whole travel seasons before digging (`travel.gd::split`, `RC16-5A-06`): short walks
/// (`dist < speed`, e.g. a 1-tile walk) take `0` full travel seasons + `1` digging season.
fn trip_seasons(ctx: &ActionCtx<'_>, realm_idx: i64, dist: f64) -> u32 {
    let speed_of = |key: &str| {
        ctx.game_data
            .and_then(|gd| gd.travel_rules.speed.get(key))
            .and_then(DataVal::as_f64)
    };
    let ground = speed_of("wilderness").unwrap_or(18.0);
    let flight = (realm_idx >= 1)
        .then(|| {
            let gd = ctx.game_data?;
            let (_, _, realm) = gd.realms.iter().nth(realm_idx as usize)?;
            gd.travel_rules
                .speed
                .get("flight")?
                .get(&realm.id)?
                .as_f64()
        })
        .flatten()
        .unwrap_or(0.0);
    let speed = ground.max(flight).max(1.0);
    ((dist / speed) - 1e-9).floor().clamp(0.0, 11.0) as u32
}

/// Returns `true` when `(tx, ty)` lies on open water or outside the walkable continent
/// (`RC16-5A-06`: checks nearest place terrain/biome plus static continent province footprints).
fn is_open_water_tile(
    tx: i32,
    ty: i32,
    ctx: &ActionCtx<'_>,
    nearest_place: Option<&PlaceRecord>,
) -> bool {
    let is_water_str = |s: &str| matches!(s, "ocean" | "sea" | "deep_water" | "water");
    if let Some(tpl) = nearest_place {
        let terrain = tpl
            .extras
            .get("terrain")
            .and_then(Value::as_str)
            .or_else(|| tpl.qi.as_ref()?.get("part_biome")?.as_str())
            .or(tpl.kind.as_deref())
            .unwrap_or("");
        if is_water_str(terrain) {
            return true;
        }
    }
    if let Some(gd) = ctx.game_data
        && !gd.provinces.is_empty()
    {
        let mut min_x = i32::MAX;
        let mut max_x = i32::MIN;
        let mut min_y = i32::MAX;
        let mut max_y = i32::MIN;
        let mut in_any_province_land = false;
        for (_, _, prov) in gd.provinces.iter() {
            let [px, py] = prov.centre;
            min_x = min_x.min(px);
            max_x = max_x.max(px);
            min_y = min_y.min(py);
            max_y = max_y.max(py);
            let dx = f64::from(tx - px);
            let dy = f64::from(ty - py);
            let dist = sim_core::gmath::sqrt(dx * dx + dy * dy);
            let r_est = (f64::from(prov.tiles.max(1)) / std::f64::consts::PI).sqrt();
            let radius = if prov.coast {
                r_est * 1.15 + 2.5
            } else {
                r_est * 1.65 + 4.0
            };
            if dist <= radius {
                in_any_province_land = true;
            }
        }
        let near_land_place = gd.places.iter().any(|(_, _, pl)| {
            if is_water_str(pl.biome.as_str()) {
                return false;
            }
            let dx = f64::from(tx - pl.tile[0]);
            let dy = f64::from(ty - pl.tile[1]);
            dx * dx + dy * dy <= 36.0
        });
        let tile_in_province = |x: i32, y: i32| {
            gd.provinces.iter().any(|(_, _, prov)| {
                let [px, py] = prov.centre;
                let dx = f64::from(x - px);
                let dy = f64::from(y - py);
                let dist = sim_core::gmath::sqrt(dx * dx + dy * dy);
                let r_est = (f64::from(prov.tiles.max(1)) / std::f64::consts::PI).sqrt();
                let radius = if prov.coast {
                    r_est * 1.15 + 2.5
                } else {
                    r_est * 1.65 + 4.0
                };
                dist <= radius
            })
        };
        let outside_envelope = tx < min_x - 3 || tx > max_x + 3 || ty < min_y - 3 || ty > max_y + 3;
        let has_continent_places = ctx.db.places.is_empty()
            || ctx.db.places.iter().any(|(_, pl)| {
                let Some(arr) = pl.tile.as_ref().and_then(Value::as_array) else {
                    return false;
                };
                let px = arr.first().and_then(Value::as_i64).unwrap_or(-9999) as i32;
                let py = arr.get(1).and_then(Value::as_i64).unwrap_or(-9999) as i32;
                tile_in_province(px, py)
            });
        if has_continent_places && (outside_envelope || (!in_any_province_land && !near_land_place))
        {
            return true;
        }
    }
    false
}

/// Baseline density of open ground in `region`: the mean natural density of its unsettled places
/// (then of all its places), never the density of the nearest seat.
fn region_baseline_density(db: &WorldDb, region: Option<&str>) -> f64 {
    let (mut wild, mut any) = ((0.0_f64, 0_u32), (0.0_f64, 0_u32));
    for (_, pl) in db.places.iter() {
        if pl.region_id.as_deref() != region || pl.kind.as_deref() == Some("abode") {
            continue;
        }
        let qi = pl.qi.as_ref();
        let Some(d) = qi
            .and_then(|q| q.get("land_density"))
            .and_then(Value::as_f64)
            .or(pl.density)
            .filter(|d| d.is_finite() && *d > 0.0)
        else {
            continue;
        };
        any = (any.0 + d, any.1 + 1);
        let settled = qi.and_then(|q| q.get("settled")).and_then(Value::as_bool) == Some(true)
            || matches!(
                pl.kind.as_deref(),
                Some(
                    "village"
                        | "town"
                        | "sect_hall"
                        | "market"
                        | "city"
                        | "great_seat"
                        | "minor_seat"
                )
            );
        if !settled {
            wild = (wild.0 + d, wild.1 + 1);
        }
    }
    let (sum, n) = if wild.1 > 0 { wild } else { any };
    if n == 0 { 1.0 } else { sum / f64::from(n) }
}

fn parse_tile_xy(tile: Option<&Value>) -> Option<(i32, i32)> {
    let a = tile?.as_array()?;
    Some((
        crate::actions::value_to_tile_i32(a.first()?)?,
        crate::actions::value_to_tile_i32(a.get(1)?)?,
    ))
}

/// Captures `(qi.shares, qi.variants)` from the nearest unsettled/regional place with valid
/// element shares (`RC19-5A-05`; falls back to balanced 5-element baseline `{20..20}`).
fn nearest_qi_profile(db: &WorldDb, tx: i32, ty: i32, near_reg: Option<&str>) -> (Value, Value) {
    let default_shares =
        || json!({"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0});
    let mut best_wild: Option<(i64, &PlaceRecord)> = None;
    let mut best_any: Option<(i64, &PlaceRecord)> = None;
    for (_, pl) in db.places.iter() {
        if pl.kind.as_deref() == Some("abode") {
            continue;
        }
        let Some(qi) = pl.qi.as_ref().and_then(Value::as_object) else {
            continue;
        };
        if qi
            .get("shares")
            .and_then(Value::as_object)
            .is_none_or(serde_json::Map::is_empty)
        {
            continue;
        }
        let Some((px, py)) = parse_tile_xy(pl.tile.as_ref()) else {
            continue;
        };
        let same_reg = near_reg.is_some() && pl.region_id.as_deref() == near_reg;
        let d2 = i64::from(tx - px).pow(2)
            + i64::from(ty - py).pow(2)
            + if same_reg { 0 } else { 1_000_000_000 };
        let settled = qi.get("settled").and_then(Value::as_bool) == Some(true)
            || matches!(
                pl.kind.as_deref(),
                Some(
                    "village"
                        | "town"
                        | "sect_hall"
                        | "market"
                        | "city"
                        | "great_seat"
                        | "minor_seat"
                )
            );
        if !settled && best_wild.is_none_or(|(bd, _)| d2 < bd) {
            best_wild = Some((d2, pl));
        }
        if best_any.is_none_or(|(bd, _)| d2 < bd) {
            best_any = Some((d2, pl));
        }
    }
    if let Some((_, pl)) = best_wild.or(best_any)
        && let Some(qi) = pl.qi.as_ref().and_then(Value::as_object)
    {
        let shares = qi.get("shares").cloned().unwrap_or_else(default_shares);
        let variants = qi
            .get("variants")
            .filter(|v| v.is_object())
            .cloned()
            .unwrap_or_else(|| json!({}));
        return (shares, variants);
    }
    (default_shares(), json!({}))
}

/// Pre-validates an `open_abode` request without burning LT or mutating `WorldDb` (`RC16-5A-06`).
pub(crate) fn validate_open_abode(
    pid: PersonId,
    tile_str: Option<&str>,
    _grade: u32,
    ctx: &ActionCtx<'_>,
) -> Result<OpenAbodePlan, Box<Reply>> {
    let fail = |c: &str, m: String| Err(Box::new(err(c, m)));
    let raw = tile_str.map(str::trim).unwrap_or("");
    let Some((tx, ty)) = raw
        .split_once(',')
        .and_then(|(a, b)| Some((a.trim().parse::<i32>().ok()?, b.trim().parse::<i32>().ok()?)))
    else {
        return fail(
            "not_open_wilderness",
            format!("Invalid tile coordinates '{raw}'."),
        );
    };
    let (gw, gh) = ctx.game_data.map_or((540, 360), |gd| {
        (
            gd.world_map_meta.grid[0].max(1) as i32,
            gd.world_map_meta.grid[1].max(1) as i32,
        )
    });
    if tx <= 0 || ty <= 0 || tx >= gw || ty >= gh {
        return fail(
            "not_open_wilderness",
            format!("Tile {raw} is not open wilderness."),
        );
    }
    if ctx
        .db
        .places
        .iter()
        .any(|(_, pl)| parse_tile_xy(pl.tile.as_ref()) == Some((tx, ty)))
    {
        return fail(
            "not_open_wilderness",
            format!("A place already stands at tile {raw}."),
        );
    }
    check_season_budget(ctx, pid, 1.0)?;
    let cur_tile = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| parse_tile_xy(pl.tile.as_ref()));
    let Some((cx, cy)) = cur_tile else {
        return fail(
            "not_open_wilderness",
            "Cave abodes can be opened from a place on the continent only.".to_owned(),
        );
    };
    let (dx, dy) = (f64::from(tx - cx), f64::from(ty - cy));
    let dist = (tx - cx).abs().max((ty - cy).abs());
    if dist > 20 {
        return fail(
            "too_far",
            format!("Travel closer to tile {raw} (dist {dist})."),
        );
    }
    let target_place_opt = ctx
        .db
        .places
        .iter()
        .filter_map(|(_, pl)| {
            let (px, py) = parse_tile_xy(pl.tile.as_ref())?;
            let d2 = i64::from(tx - px).pow(2) + i64::from(ty - py).pow(2);
            Some((d2, pl))
        })
        .min_by_key(|(d2, _)| *d2)
        .map(|(_, pl)| pl);
    if is_open_water_tile(tx, ty, ctx, target_place_opt) {
        return fail(
            "invalid_terrain",
            "Cannot open a cave abode on open water.".to_owned(),
        );
    }
    let near_reg = target_place_opt.and_then(|pl| pl.region_id.clone());
    let near_prov = target_place_opt.and_then(|pl| pl.province_id.clone());
    let real_density = region_baseline_density(ctx.db, near_reg.as_deref());
    let (temp_c, rain_mm) = match target_place_opt.and_then(|pl| Some((pl.temp_c?, pl.rain_mm?))) {
        Some((t, r)) if t.is_finite() && r.is_finite() => (t, r),
        _ => {
            let reg = ctx
                .game_data
                .zip(
                    near_reg
                        .as_deref()
                        .and_then(|s| s.parse::<RegionId>().ok())
                        .map(IdKey::get),
                )
                .and_then(|(gd, rid)| {
                    gd.regions
                        .iter()
                        .find_map(|(_, _, r)| (r.id == rid).then_some(r))
                });
            let t = reg.map_or(18.0, |r| (r.mean_temp_c * 10.0).round() / 10.0);
            let r = reg.map_or(800.0, |r| r.mean_rain_mm.max(0.0).round());
            (t.clamp(-10.0, 40.0), r.clamp(0.0, 1600.0))
        }
    };
    let (qi_shares, qi_variants) = nearest_qi_profile(ctx.db, tx, ty, near_reg.as_deref());
    let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
    let abode_cost_frac = ctx
        .game_data
        .and_then(|gd| gd.map_works.config.get("abode_cost_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    let cost = sim_core::gmath::round(realm_lt_max_for(ctx.game_data, realm_idx) * abode_cost_frac)
        .max(1.0);
    let travel_seasons = trip_seasons(ctx, realm_idx, sim_core::gmath::sqrt(dx * dx + dy * dy));
    if !can_alloc_table_ids(ctx.db, "places", 1) {
        return fail(
            "alloc_failed",
            "abode place ID allocation failed".to_owned(),
        );
    }
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return fail(
            "insufficient_stones",
            format!("insufficient stones (need {cost:.0} LT)"),
        );
    }
    Ok(OpenAbodePlan {
        tx,
        ty,
        raw: raw.to_owned(),
        near_reg,
        near_prov,
        real_density,
        temp_c,
        rain_mm,
        qi_shares,
        qi_variants,
        cost,
        travel_seasons,
    })
}

/// Commits a pre-validated [`OpenAbodePlan`] after travel completes (`RC16-5A-06`).
/// When `spend_budget` is `false`, the host advances the digging season immediately afterward.
pub(crate) fn commit_open_abode(
    pid: PersonId,
    plan: &OpenAbodePlan,
    spend_budget: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if ctx
        .db
        .places
        .iter()
        .any(|(_, pl)| parse_tile_xy(pl.tile.as_ref()) == Some((plan.tx, plan.ty)))
    {
        return err(
            "not_open_wilderness",
            format!("A place already stands at tile {}.", plan.raw),
        );
    }
    let next_season = if spend_budget {
        match check_season_budget(ctx, pid, 1.0) {
            Ok(s) => Some(s),
            Err(r) => return *r,
        }
    } else {
        None
    };
    if !can_alloc_table_ids(ctx.db, "places", 1) {
        return err("alloc_failed", "abode place ID allocation failed");
    }
    let prev_home = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .filter(|s| !s.is_empty());
    if let Some(r) = try_burn_lt(ctx, pid, plan.cost, MoneyCause::Works) {
        return r;
    }
    if let Some(old_h) = prev_home {
        leave_abode(ctx.db, pid, &old_h);
        on_player_leave_home_gp(ctx, pid, &old_h);
    }
    let Some(new_lid) = PlaceId::from_u32(ctx.db.alloc_id("places")) else {
        return err("alloc_failed", "abode place ID allocation failed");
    };
    let place_id_s = format!("l{}", new_lid.get());
    let pid_str = pid.to_string();
    let qi = json!({
        "abode": {
            "owner": pid_str,
            "grade": 1,
            "unpaid": 0,
            "pending": 0,
            "state": "open",
            "claim_season": true,
            "order": [],
            "dormant": [],
        },
        "land_density": plan.real_density,
        "shares": plan.qi_shares,
        "variants": plan.qi_variants,
    });
    ctx.db.upsert_place(
        new_lid,
        PlaceRecord {
            id: place_id_s.clone(),
            name: format!("Cave Abode ({},{})", plan.tx, plan.ty),
            place_type: Some("dong_phu".to_owned()),
            kind: Some("abode".to_owned()),
            tile: Some(json!([plan.tx, plan.ty])),
            region_id: plan.near_reg.clone(),
            province_id: plan.near_prov.clone(),
            owner_key: Some(Value::String(pid_str)),
            density: Some(plan.real_density),
            temp_c: Some(plan.temp_c),
            rain_mm: Some(plan.rain_mm),
            qi: Some(qi),
            ..PlaceRecord::default()
        },
    );
    if let Some(ref reg_s) = plan.near_reg
        && let Ok(rid) = reg_s.parse::<RegionId>()
        && let Some(reg) = ctx.db.regions.get_mut(rid)
        && !reg.places.contains(&place_id_s)
    {
        reg.places.push(place_id_s.clone());
    }
    if let Some(ref prov_s) = plan.near_prov
        && let Some(prid) = sim_state::parse_prefixed_id::<ProvinceId>("v", prov_s)
        && let Some(prov) = ctx.db.provinces.get_mut(prid)
        && !prov.places.contains(&place_id_s)
    {
        prov.places.push(place_id_s.clone());
    }
    let _ = ctx.db.set_person_location(pid, Some(new_lid));
    let beasts: Vec<PersonId> = ctx
        .db
        .people
        .get(pid)
        .map(|p| {
            p.beasts
                .iter()
                .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                .collect()
        })
        .unwrap_or_default();
    for bid in beasts {
        if ctx.db.people.get(bid).is_some_and(|b| b.alive) {
            let _ = ctx.db.set_person_location(bid, Some(new_lid));
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.home_id = Some(place_id_s.clone());
        p.abode_grade = Some(1);
        p.abode_unpaid = Some(0);
        p.extras.shift_remove("travel_job");
        p.extras.shift_remove(ABODE_TRIP_KEY);
    }
    crate::ticker::helpers::mark_person_visited_and_known(ctx.db, ctx.session, pid, &place_id_s);
    sync_person_home_works(ctx.db, pid);
    if let Some(ns) = next_season {
        commit_season_budget(ctx, pid, ns);
    }
    ack(
        "open_abode",
        format!(
            "opened cave abode {place_id_s} at tile {} after {} season(s) of travel (paid {:.0} LT)",
            plan.raw, plan.travel_seasons, plan.cost
        ),
    )
}

pub(super) fn op_open_abode(
    pid: PersonId,
    tile_str: Option<&str>,
    grade: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let plan = match validate_open_abode(pid, tile_str, grade, ctx) {
        Ok(p) => p,
        Err(r) => return *r,
    };
    commit_open_abode(pid, &plan, true, ctx)
}
