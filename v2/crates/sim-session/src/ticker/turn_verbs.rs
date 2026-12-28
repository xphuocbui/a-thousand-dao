//! Turn-verb execution helpers extracted from `host_commands.rs` (`Travel`, `Explore`, `Mission`,
//! `DrawTalisman`, `RetreatUntilRipe`).

#[path = "talisman_inputs.rs"]
mod talisman_inputs;
#[path = "turn_verbs_craft.rs"]
mod turn_verbs_craft;
pub(crate) use turn_verbs_craft::{exec_draw_talisman_turn_verb, exec_explore_turn_verb};

use serde_json::{Value, json};
use sim_core::{IdKey, PersonId, PlaceId};
use sim_data::{DataVal, GameData};
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_world::sects::members::change_standing;

use crate::SimHost;

/// Starts a real multi-season travel journey using `gd.travel_rules` (biome/speed/flight/hazards).
/// Flight has ZERO Linh Thạch fee — `flight_drain_per_season` is a combat arrival Qi drain (`RC5B-P1-08`).
pub(crate) fn start_travel_turn_verb(
    host: &mut SimHost,
    dest: PlaceId,
) -> Result<u32, (&'static str, String)> {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return Ok(1);
    };
    let max_r = host
        .game_data
        .as_deref()
        .map_or(4_usize, |gd| gd.realms.len().saturating_sub(1));
    let dest_s = format!("l{}", dest.get());
    let (cur_lid_opt, cur_tile, realm_idx, existing_job, route_posture, use_speed_tal, use_conceal_tal) =
        match host.db.people.get(pid) {
            Some(p) => {
                let lid = p
                    .location_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id::<PlaceId>("l", s));
                let tile = lid
                    .and_then(|l| host.db.places.get(l))
                    .and_then(|pl| pl.tile.as_ref())
                    .and_then(Value::as_array)
                    .and_then(|a| tile_xy(a));
                let job = p.extras.get("travel_job").and_then(|j| {
                    let rem = j.get("seasons_left").and_then(Value::as_i64)?;
                    if rem <= 0 {
                        return None;
                    }
                    let prev_dest = j
                        .get("dest_id")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned();
                    Some((rem as u32, prev_dest))
                });
                let posture = p
                    .extras
                    .get("travel_route_posture")
                    .and_then(Value::as_str)
                    .unwrap_or("fastest")
                    .trim()
                    .to_ascii_lowercase();
                let spd = p
                    .extras
                    .get("utility_talisman:travel")
                    .and_then(Value::as_bool)
                    == Some(true);
                let cnc = p
                    .extras
                    .get("utility_talisman:conceal")
                    .and_then(Value::as_bool)
                    == Some(true);
                (
                    lid,
                    tile,
                    (p.realm_index.max(0) as usize).min(max_r),
                    job,
                    posture,
                    spd,
                    cnc,
                )
            }
            None => return Ok(1),
        };
    // RC5B-P1-08: reject changing destination mid-trip instead of silently ignoring it.
    if let Some((rem, prev_dest)) = existing_job {
        if prev_dest == dest_s {
            return Ok(rem);
        }
        return Err((
            "travel_in_progress",
            format!("Already traveling to {prev_dest} ({rem} seasons remaining)."),
        ));
    }
    // RC16-5B-21: refuse same-place travel instead of clamping 0.0 seasons to 1.
    if cur_lid_opt == Some(dest) {
        return Err(("already_there", "Already at this location.".to_owned()));
    }
    let dest_tile = host
        .db
        .places
        .get(dest)
        .and_then(|pl| pl.tile.as_ref())
        .and_then(Value::as_array)
        .and_then(|a| tile_xy(a));
    let danger = host
        .db
        .places
        .get(dest)
        .and_then(|pl| pl.danger)
        .unwrap_or(1.0)
        .clamp(1.0, 4.0) as usize;
    let is_safest = matches!(route_posture.as_str(), "safest" | "safe");
    let route_seasons = cur_lid_opt.and_then(|start| bfs_route_seasons(host, start, dest, is_safest));
    let (road_sp, eff_sp, hz_arr, mode_factor, fly_drain) =
        travel_speed_params(host.game_data.as_deref(), realm_idx);
    let speed_ratio = (road_sp / eff_sp).clamp(0.05, 1.0);
    let hz_base = hz_arr.get(danger - 1).copied().unwrap_or(0.15);
    let mut hazard_rate = (1.0 - sim_core::gmath::exp(-hz_base * mode_factor)).clamp(0.0, 0.7);
    if is_safest {
        hazard_rate = (hazard_rate * 0.65).clamp(0.0, 0.7);
    }
    let mut raw_seasons = match route_seasons {
        Some(r_seas) => {
            if realm_idx >= 1 {
                r_seas * speed_ratio
            } else {
                r_seas
            }
        }
        None => match (cur_tile, dest_tile) {
            (Some(a), Some(b)) => {
                let dx = f64::from(a[0] - b[0]);
                let dy = f64::from(a[1] - b[1]);
                let tiles = (dx * dx + dy * dy).sqrt();
                tiles / eff_sp
            }
            _ => 1.0,
        },
    };
    if is_safest && route_seasons.is_none() {
        raw_seasons *= 1.15;
    }
    // Honor armed travel/conceal utility talismans (`suc_dia`/`than_hanh`, `an_than`/`an_khi`).
    if use_speed_tal
        && let Some(iid) = find_travel_utility_talisman(host, pid, "travel", &["suc_dia", "than_hanh"])
    {
        let (spd_pct, max_s) = host.game_data.as_deref().map_or((100.0, 2.0), |gd| {
            (
                gd.crafting_talismans
                    .config
                    .get("suc_dia_travel_speed_pct")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(100.0),
                gd.crafting_talismans
                    .config
                    .get("suc_dia_max_seasons")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(2.0),
            )
        });
        let mult = (1.0 + spd_pct.max(0.0) / 100.0).max(1.0);
        let compressed = raw_seasons.min(max_s * mult) / mult;
        let remainder = (raw_seasons - max_s * mult).max(0.0);
        raw_seasons = compressed + remainder;
        consume_one_host_item(host, iid);
        if let Some(p) = host.db.people.get_mut(pid) {
            p.extras.shift_remove("utility_talisman:travel");
            p.extras.shift_remove("utility_talisman_item:travel");
        }
    }
    if use_conceal_tal
        && let Some(iid) = find_travel_utility_talisman(host, pid, "conceal", &["an_than", "an_khi"])
    {
        let cnc_mult = host
            .game_data
            .as_deref()
            .and_then(|gd| gd.crafting_talismans.config.get("conceal_hazard_mult"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.5)
            .clamp(0.05, 1.0);
        hazard_rate = (hazard_rate * cnc_mult).clamp(0.0, 0.7);
        consume_one_host_item(host, iid);
        if let Some(p) = host.db.people.get_mut(pid) {
            p.extras.shift_remove("utility_talisman:conceal");
            p.extras.shift_remove("utility_talisman_item:conceal");
        }
    }
    let seasons_needed = raw_seasons.ceil().clamp(1.0, 12.0) as u32;
    // Flight Qi arrival drain (ZERO Linh Thạch fee, `travel.gd:525-562`).
    let flight_pool_arrive = if realm_idx >= 1 {
        (1.0 - fly_drain).clamp(0.0, 1.0)
    } else {
        1.0
    };
    if seasons_needed <= 1 {
        // RC5B-P1-08: evaluate data-driven hazard on 1-season trips as well.
        let mut trng = sim_core::GodotPcg32::keyed_str(&format!(
            "travel_hz:{}:{}:{}:{pid}",
            host.seed, host.year, host.season
        ));
        let injury = (0.04 * (danger as f64)).clamp(0.04, 0.20);
        if let Some(p) = host.db.people.get_mut(pid) {
            p.extras
                .insert("flight_pool_arrive".to_owned(), json!(flight_pool_arrive));
            if f64::from(trng.randf()) < hazard_rate {
                // RC14-5B-13: defer 1-season hazard until post-`vit_recov` inside `mortal_pre_tick`.
                p.extras
                    .insert("pending_travel_hazard".to_owned(), json!(injury));
            }
        }
        let _ = host.db.set_person_location(pid, Some(dest));
        let _ = sim_story::quests::stages::on_arrive_place(&mut host.db, pid, &dest_s);
        super::helpers::mark_person_visited_and_known_with_gd(
            &mut host.db,
            &mut host.session,
            host.game_data.as_deref(),
            pid,
            &dest_s,
        );
        relocate_player_beasts(host, pid, dest);
    } else if let Some(p) = host.db.people.get_mut(pid) {
        p.extras
            .insert("flight_pool_arrive".to_owned(), json!(flight_pool_arrive));
        p.extras.insert(
            "travel_job".to_owned(),
            json!({
                "dest_id": dest_s,
                "seasons_left": seasons_needed,
                "hazard_rate": hazard_rate,
                "danger": danger,
            }),
        );
    }
    Ok(seasons_needed)
}

/// Executes a real sect `Mission` scaled by `session_actions.mission` (LT, standing, contrib, injury).
/// Returns `Err((code, msg))` on cap/standing/sect failure (`RC16-5B-21`) and defers vitality loss
/// via `pending_mission_injury` (`RC16-5B-16`).
pub(crate) fn exec_mission_turn_verb(
    host: &mut SimHost,
) -> Result<(), (&'static str, &'static str)> {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return Err(("no_player", "No active embodied player character."));
    };
    let max_r = host
        .game_data
        .as_deref()
        .map_or(4_usize, |gd| gd.realms.len().saturating_sub(1));
    let Some((sid, realm_idx)) = host.db.people.get(pid).and_then(|p| {
        let sid = p.parsed_sect_id()?;
        host.db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref() == Some("active"))
            .then_some(())?;
        Some((sid, (p.realm_index.max(0) as usize).min(max_r)))
    }) else {
        return Err((
            "no_active_sect",
            "No active sect membership for sect mission.",
        ));
    };
    // Enforce annual mission cap & non-hostile standing (`RC05-P3-15`).
    let max_per_year = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            gd.session_actions
                .sections
                .get("mission")?
                .get("max_per_year")?
                .as_i64()
        })
        .unwrap_or(4)
        .max(1);
    let (prev_yr, prev_cnt) = host.db.people.get(pid).map_or((0, 0), |p| {
        (
            p.extras
                .get("mission_year")
                .and_then(Value::as_i64)
                .unwrap_or(-1),
            p.extras
                .get("mission_count_year")
                .and_then(Value::as_i64)
                .unwrap_or(0),
        )
    });
    let cur_cnt = if prev_yr == i64::from(host.year) {
        prev_cnt
    } else {
        0
    };
    if cur_cnt >= max_per_year {
        return Err((
            "mission_cap_reached",
            "Maximum sect missions completed this year.",
        ));
    }
    let st_key = sim_world::sects::members::standing_key(sid, pid);
    let standing_ok = host
        .db
        .standing
        .get(&st_key)
        .is_none_or(|st| st.standing >= -10.0);
    if !standing_ok {
        return Err((
            "hostile_standing",
            "Your sect standing is too low to accept sect missions.",
        ));
    }
    let scales = [1.0, 8.0, 60.0, 400.0, 3_000.0];
    let (base_income, scale, injury_p, loss_pct) = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            let m = gd.session_actions.sections.get("mission")?;
            let slug = gd
                .realms
                .iter()
                .nth(realm_idx)
                .map(|(_, _, r)| r.id.as_str())
                .unwrap_or("luyen_khi");
            Some((
                m.get("sect_base_income")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(10.0),
                m.get("income_realm_scale")
                    .and_then(|s| s.get(slug))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(scales[realm_idx]),
                m.get("injury_chance")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.1),
                m.get("injury_khi_huyet_loss_pct")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(20.0),
            ))
        })
        .unwrap_or((10.0, scales[realm_idx], 0.1, 20.0));
    let income_mult = host
        .game_data
        .as_deref()
        .zip(host.db.people.get(pid))
        .map_or(1.0, |(gd, p)| {
            let graphs = super::runtime::runtime_graphs(&host.ticker_rt);
            let sheet =
                crate::views::fight::fight_compile::build_full_sheet(p, &host.db, gd, graphs);
            let lc = sim_rules::character::LinhCan::from_person(p);
            sim_rules::character::mission_income(&lc, gd, &sheet)
                .total
                .max(0.0)
        });
    let pay = (base_income * scale * income_mult)
        .min(host.db.ledger.balance(&Holder::Sect(sid)).max(0.0));
    if pay > 0.0 {
        let _ = host.db.ledger.transfer(
            &Holder::Sect(sid),
            &Holder::Player,
            pay,
            &MoneyCause::Moved("mission".to_owned()),
        );
    }
    let _ = change_standing(&mut host.db, sid, pid, 2.0, 10.0 + (realm_idx as f64) * 5.0);
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras
            .insert("mission_year".to_owned(), json!(i64::from(host.year)));
        p.extras
            .insert("mission_count_year".to_owned(), json!(cur_cnt + 1));
    }
    // RC16-5B-16 / IC-W16-M3-INT-02: defer vitality loss until after `+vit_recov` in `mortal_pre_tick`.
    if f64::from(host.rng.randf()) < injury_p
        && let Some(p) = host.db.people.get_mut(pid)
    {
        let prev = p
            .extras
            .get("pending_mission_injury")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        p.extras.insert(
            "pending_mission_injury".to_owned(),
            json!(prev + loss_pct * 0.01),
        );
    }
    Ok(())
}

pub(crate) fn player_has_ripe_herb(host: &SimHost, target_opt: Option<&str>) -> bool {
    let want_herbs: Vec<String> = target_opt
        .filter(|s| !s.trim().is_empty())
        .map(|t| {
            let mut out = vec![t.to_owned()];
            if let Some(gd) = host.game_data.as_deref()
                && let Some(r) = gd.items_recipes.recipes.get_by_key(t)
            {
                for ing in &r.ingredients {
                    if !ing.usual.is_empty() {
                        out.push(ing.usual.clone());
                    }
                }
            }
            out
        })
        .unwrap_or_default();
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return false;
    };
    let pid_s = pid.to_string();
    // Check item-backed planted herbs first (`ItemRecord { kind: "herb", plot: Some(_) }`) (`RC505-P1-20`).
    let has_item_ripe = host.db.items_by_owner(&pid_s).iter().any(|&iid| {
        let Some(it) = host.db.items.get(iid) else {
            return false;
        };
        if it.kind.as_deref() != Some("herb")
            || super::helpers::herb_growth::parse_plot_index(it.plot.as_ref()).is_none()
            || it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        {
            return false;
        }
        let tpl = it.template_id.as_deref().unwrap_or("");
        let mature_y = host
            .game_data
            .as_deref()
            .and_then(|gd| gd.items_herbs.herbs.get_by_key(tpl))
            .map_or(1.0, |h| h.mature_years.max(0.25));
        let match_target = want_herbs.is_empty() || want_herbs.iter().any(|w| w == tpl);
        it.age.unwrap_or(0.0) >= mature_y && match_target
    });
    if has_item_ripe {
        return true;
    }
    host.db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("herb_plots"))
        .and_then(Value::as_array)
        .is_some_and(|plots| {
            plots.iter().any(|pl| {
                let is_ripe = pl.get("ripe").and_then(Value::as_bool).unwrap_or(false)
                    || pl.get("age").and_then(Value::as_f64).unwrap_or(0.0)
                        >= pl.get("mature_age").and_then(Value::as_f64).unwrap_or(4.0);
                let match_target = want_herbs.is_empty()
                    || pl
                        .get("herb_id")
                        .and_then(Value::as_str)
                        .is_some_and(|h| want_herbs.iter().any(|w| w == h));
                is_ripe && match_target
            })
        })
}

fn bfs_route_seasons(host: &SimHost, start: PlaceId, dest: PlaceId, safest: bool) -> Option<f64> {
    if start == dest {
        return Some(0.0);
    }
    const SCALE: f64 = 1_000_000.0;
    const MAX_COST_Q: u64 = 64_000_000;
    let hz_weight = if safest {
        host.game_data
            .as_deref()
            .and_then(|gd| gd.travel_rules.config.get("safe_roads_hazard_weight"))
            .and_then(DataVal::as_f64)
            .unwrap_or(6.0)
            .max(0.0)
    } else {
        0.0
    };
    let mut best: std::collections::BTreeMap<u32, (u64, u64)> = std::collections::BTreeMap::new();
    let mut heap: std::collections::BinaryHeap<std::cmp::Reverse<(u64, u64, u32)>> =
        std::collections::BinaryHeap::new();
    best.insert(start.get(), (0, 0));
    heap.push(std::cmp::Reverse((0, 0, start.get())));
    while let Some(std::cmp::Reverse((score_q, seas_q, cur_raw))) = heap.pop() {
        if cur_raw == dest.get() {
            return Some((seas_q as f64) / SCALE);
        }
        if best.get(&cur_raw).is_some_and(|&(prev, _)| score_q > prev) {
            continue;
        }
        let Some(cur) = PlaceId::from_u32(cur_raw) else {
            continue;
        };
        let Some(pl) = host.db.places.get(cur) else {
            continue;
        };
        for lk in &pl.links {
            let Some(next) = parse_prefixed_id::<PlaceId>("l", &lk.to) else {
                continue;
            };
            let step_s = lk.seasons.max(0.05);
            let next_danger = if safest {
                host.db
                    .places
                    .get(next)
                    .and_then(|npl| npl.danger)
                    .unwrap_or(1.0)
                    .clamp(1.0, 4.0)
            } else {
                0.0
            };
            let step_score = step_s + hz_weight * (next_danger - 1.0).max(0.0) * 0.15 * step_s;
            let next_seas_q = seas_q.saturating_add((step_s * SCALE).round() as u64);
            let next_score_q = score_q.saturating_add((step_score * SCALE).round() as u64);
            if next_seas_q <= MAX_COST_Q
                && best
                    .get(&next.get())
                    .is_none_or(|&(prev, _)| next_score_q < prev)
            {
                best.insert(next.get(), (next_score_q, next_seas_q));
                heap.push(std::cmp::Reverse((next_score_q, next_seas_q, next.get())));
            }
        }
    }
    None
}

fn find_travel_utility_talisman(
    host: &SimHost,
    pid: PersonId,
    ctx_key: &str,
    allowed_tpls: &[&str],
) -> Option<sim_core::ItemId> {
    let p_str = pid.to_string();
    let is_ok = |it: &sim_data::ItemRecord| {
        it.owner_id.as_deref() == Some(p_str.as_str())
            && it.kind.as_deref() == Some("talisman")
            && it.is_phu_bao != Some(true)
            && it.qty.unwrap_or(0.0) > 0.0
            && !it.reserved.unwrap_or(false)
            && !it.consigned.unwrap_or(false)
            && it.lost != Some(true)
            && it
                .extras
                .get("destroyed_year")
                .is_none_or(Value::is_null)
            && allowed_tpls.contains(&crate::actions::item_template_id(it))
    };
    if let Some(pref_id) = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get(&format!("utility_talisman_item:{ctx_key}")))
        .and_then(Value::as_str)
        .and_then(|s| parse_prefixed_id::<sim_core::ItemId>("i", s))
        && host.db.items.get(pref_id).is_some_and(is_ok)
    {
        return Some(pref_id);
    }
    host.db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .find(|&iid| host.db.items.get(iid).is_some_and(is_ok))
}

fn consume_one_host_item(host: &mut SimHost, iid: sim_core::ItemId) {
    let qty = host.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
    if qty <= 1.0 {
        let _ = host.db.remove_item(iid);
    } else if let Some(it) = host.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
}

pub(crate) fn player_has_active_travel(host: &SimHost) -> bool {
    host.session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| host.db.people.get(pid))
        .is_some_and(|p| p.extras.contains_key("travel_job"))
}

fn travel_speed_params(gd: Option<&GameData>, realm_idx: usize) -> (f64, f64, Vec<f64>, f64, f64) {
    let Some(data) = gd else {
        let sp = if realm_idx >= 1 { 135.0 } else { 54.0 };
        let mf = if realm_idx >= 1 { 0.25 } else { 0.4 };
        return (54.0, sp, vec![0.15, 0.35, 0.7, 1.2], mf, 0.6);
    };
    let tr = &data.travel_rules;
    let realm_slug = data
        .realms
        .iter()
        .nth(realm_idx)
        .map(|(_, _, r)| r.id.as_str())
        .unwrap_or("luyen_khi");
    let road_sp = tr
        .speed
        .get("road")
        .and_then(DataVal::as_f64)
        .unwrap_or(54.0)
        .max(10.0);
    let sp = if realm_idx >= 1 {
        tr.speed
            .get("flight")
            .and_then(|f| f.get(realm_slug))
            .and_then(DataVal::as_f64)
            .unwrap_or(road_sp * 2.5)
    } else {
        road_sp
    };
    let mf_key = if realm_idx >= 1 { "flight" } else { "road" };
    let mode_factor = tr
        .config
        .get("mode_factor")
        .and_then(|m| m.get(mf_key))
        .and_then(DataVal::as_f64)
        .unwrap_or(if realm_idx >= 1 { 0.25 } else { 0.4 });
    let drain = tr
        .config
        .get("flight_drain_per_season")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.6);
    (
        road_sp,
        sp.max(10.0),
        tr.hazard_per_season.clone(),
        mode_factor,
        drain,
    )
}

/// Parses `[x, y]` tile coordinates tolerating BOTH `i64` and finite `f64` JSON numbers
/// (Godot v1 exports serialize `[147.0, 95.0]`; `RC14-5B-04`).
pub(super) fn tile_xy(a: &[Value]) -> Option<[i32; 2]> {
    let parse_coord = |v: &Value| -> Option<i32> {
        v.as_i64().and_then(|n| i32::try_from(n).ok()).or_else(|| {
            v.as_f64()
                .filter(|f| f.is_finite())
                .map(|f| f.round() as i32)
        })
    };
    let x = a.first().and_then(parse_coord)?;
    let y = a.get(1).and_then(parse_coord)?;
    Some([x, y])
}

fn relocate_player_beasts(host: &mut SimHost, pid: PersonId, dest: PlaceId) {
    let beasts: Vec<PersonId> = host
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
        if host.db.people.get(bid).is_some_and(|b| b.alive) {
            let _ = host.db.set_person_location(bid, Some(dest));
        }
    }
}

/// Evaluates all 6 granular retreat auto-wake keys (`quest_deadline`, `heart_demon`,
/// `watched_auction`, `upkeep_shortfall`, `open_secret_realm`, `ripe_herb`).
pub(crate) fn check_granular_retreat_wake(
    host: &SimHost,
    pid: PersonId,
    verb: sim_api::TurnVerb,
    target_id: Option<&str>,
    prev_tam_ma: f64,
) -> bool {
    let prefs = &host.session.retreat_wake_prefs;
    let master = prefs.get("wake_on_event").copied().unwrap_or(true);
    let enabled = |k: &str| prefs.get(k).copied().unwrap_or(master);
    let cur_abs = i64::from(host.year) * 4 + i64::from(host.season);
    let pid_s = pid.to_string();

    if enabled("quest_deadline")
        && host.db.quests.values().any(|q| {
            let st = q.fields.get("status").and_then(Value::as_str).unwrap_or("");
            let owned = q
                .fields
                .get("person_id")
                .or_else(|| q.fields.get("player_id"))
                .and_then(Value::as_str)
                .is_none_or(|o| o.is_empty() || o == pid_s);
            let dl = q
                .fields
                .get("deadline_season")
                .or_else(|| q.fields.get("deadline"))
                .and_then(Value::as_i64);
            owned
                && matches!(st, "active" | "accepted" | "open")
                && dl.is_some_and(|d| d >= cur_abs && d - cur_abs <= 2)
        })
    {
        return true;
    }
    if enabled("heart_demon")
        && host
            .db
            .people
            .get(pid)
            .is_some_and(|p| p.tam_ma >= 60.0 && (prev_tam_ma < 60.0 || p.tam_ma > prev_tam_ma))
    {
        return true;
    }
    if enabled("watched_auction") {
        let watched_lots = host
            .db
            .people
            .get(pid)
            .and_then(|p| p.extras.get("watched_auction_lots"));
        let open_watched = host.db.auctions.values().any(|a| {
            if !matches!(a.status.as_str(), "open" | "live") {
                return false;
            }
            if host.watched_targets.contains_key(&a.id) {
                return true;
            }
            let pfx = format!("{}:", a.id);
            match watched_lots {
                Some(Value::Array(arr)) => arr
                    .iter()
                    .filter_map(Value::as_str)
                    .any(|s| s.starts_with(&pfx)),
                Some(Value::Object(map)) => map
                    .iter()
                    .any(|(k, v)| k.starts_with(&pfx) && v.as_bool() == Some(true)),
                _ => false,
            }
        });
        if open_watched {
            return true;
        }
    }
    if enabled("upkeep_shortfall")
        && host.db.people.get(pid).is_some_and(|p| p.abode_unpaid.unwrap_or(0) > 0)
    {
        return true;
    }
    if enabled("open_secret_realm")
        && host.db.places.values().any(|pl| {
            let is_sr = matches!(pl.kind.as_deref().or(pl.place_type.as_deref()), Some("secret_realm" | "bi_canh" | "secret"))
                || pl.extras.get("secret_realm").and_then(Value::as_bool) == Some(true);
            let is_open = pl.extras.get("open").and_then(Value::as_bool) == Some(true)
                || pl.extras.get("open_until").and_then(Value::as_i64).is_some_and(|u| u >= cur_abs);
            is_sr && is_open && crate::views::is_place_visible(pl, Some(&host.session), &host.db, host.observer_mode)
        })
    {
        return true;
    }
    if enabled("ripe_herb")
        && player_has_ripe_herb(host, matches!(verb, sim_api::TurnVerb::RetreatUntilRipe).then_some(target_id).flatten())
    {
        return true;
    }
    false
}
