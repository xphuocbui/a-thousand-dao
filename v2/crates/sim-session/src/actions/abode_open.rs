//! Opening a cave abode on a wilderness tile (`RC15-5A-28`; `game_session.gd:3561-3700`).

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

/// Whole seasons of the walk or flight to a wilderness tile `dist` tiles away (`travel.gd::split`).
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
    (dist / speed - 1e-9).ceil().clamp(1.0, 12.0) as u32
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

pub(super) fn op_open_abode(
    pid: PersonId,
    tile_str: Option<&str>,
    _grade: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = tile_str.map(str::trim).unwrap_or("");
    let Some((tx, ty)) = raw
        .split_once(',')
        .and_then(|(a, b)| Some((a.trim().parse::<i32>().ok()?, b.trim().parse::<i32>().ok()?)))
    else {
        return err(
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
        return err(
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
        return err(
            "not_open_wilderness",
            format!("A place already stands at tile {raw}."),
        );
    }
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let cur_tile = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| parse_tile_xy(pl.tile.as_ref()));
    let Some((cx, cy)) = cur_tile else {
        return err(
            "not_open_wilderness",
            "Cave abodes can be opened from a place on the continent only.",
        );
    };
    let (dx, dy) = (f64::from(tx - cx), f64::from(ty - cy));
    let dist = (tx - cx).abs().max((ty - cy).abs());
    if dist > 20 {
        return err(
            "too_far",
            format!("Travel closer to tile {raw} (dist {dist})."),
        );
    }
    // Source terrain, region_id, and province_id from the target tile's nearest place.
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
    if let Some(tpl) = target_place_opt
        && matches!(
            tpl.extras
                .get("terrain")
                .and_then(Value::as_str)
                .or_else(|| tpl.qi.as_ref()?.get("part_biome")?.as_str())
                .unwrap_or(""),
            "ocean" | "sea" | "deep_water" | "water"
        )
    {
        return err("invalid_terrain", "Cannot open a cave abode on open water.");
    }
    let near_reg = target_place_opt.and_then(|pl| pl.region_id.clone());
    let near_prov = target_place_opt.and_then(|pl| pl.province_id.clone());
    let real_density = region_baseline_density(ctx.db, near_reg.as_deref());
    let prev_home = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .filter(|s| !s.is_empty());
    let realm_idx = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
    let abode_cost_frac = ctx
        .game_data
        .and_then(|gd| gd.map_works.config.get("abode_cost_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    let cost = sim_core::gmath::round(realm_lt_max_for(ctx.game_data, realm_idx) * abode_cost_frac)
        .max(1.0);
    let trip = trip_seasons(ctx, realm_idx, sim_core::gmath::sqrt(dx * dx + dy * dy));
    if !can_alloc_table_ids(ctx.db, "places", 1) {
        return err("alloc_failed", "abode place ID allocation failed");
    }
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Works) {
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
            "order": [],
            "dormant": [],
        },
        "land_density": real_density,
    });
    ctx.db.upsert_place(
        new_lid,
        PlaceRecord {
            id: place_id_s.clone(),
            name: format!("Cave Abode ({tx},{ty})"),
            place_type: Some("dong_phu".to_owned()),
            kind: Some("abode".to_owned()),
            tile: Some(json!([tx, ty])),
            region_id: near_reg.clone(),
            province_id: near_prov.clone(),
            owner_key: Some(Value::String(pid_str)),
            density: Some(real_density),
            qi: Some(qi),
            ..PlaceRecord::default()
        },
    );
    if let Some(ref reg_s) = near_reg
        && let Ok(rid) = reg_s.parse::<RegionId>()
        && let Some(reg) = ctx.db.regions.get_mut(rid)
        && !reg.places.contains(&place_id_s)
    {
        reg.places.push(place_id_s.clone());
    }
    if let Some(ref prov_s) = near_prov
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
        p.extras.insert(ABODE_TRIP_KEY.to_owned(), json!(trip));
    }
    crate::ticker::helpers::mark_person_visited_and_known(ctx.db, ctx.session, pid, &place_id_s);
    sync_person_home_works(ctx.db, pid);
    commit_season_budget(ctx, pid, next_season);
    ack(
        "open_abode",
        format!(
            "opened cave abode {place_id_s} at tile {raw} after {trip} season(s) of travel (paid {cost:.0} LT)"
        ),
    )
}
