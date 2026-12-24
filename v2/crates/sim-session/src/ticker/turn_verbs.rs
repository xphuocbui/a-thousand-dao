//! Turn-verb execution helpers extracted from `host_commands.rs` (`Travel`, `Explore`, `Mission`,
//! `DrawTalisman`, `RetreatUntilRipe`).

use serde_json::{Value, json};
use sim_core::{EventId, IdKey, ItemId, PersonId, PlaceId};
use sim_data::{DataVal, EventRecord, GameData, ItemRecord};
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_world::sects::members::change_standing;

use crate::SimHost;

/// Starts a real multi-season travel journey using `gd.travel_rules` (biome/speed/flight/hazards).
/// Returns the estimated seasons required (`>= 1`).
pub(crate) fn start_travel_turn_verb(host: &mut SimHost, dest: PlaceId) -> u32 {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return 1;
    };
    let (cur_lid_opt, cur_tile, realm_idx) = match host.db.people.get(pid) {
        Some(p) => {
            let lid = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s));
            let tile = lid
                .and_then(|l| host.db.places.get(l))
                .and_then(|pl| pl.tile.as_ref())
                .and_then(Value::as_array)
                .map(|a| tile_xy(a));
            (lid, tile, p.realm_index.clamp(0, 4) as usize)
        }
        None => return 1,
    };
    let dest_tile = host
        .db
        .places
        .get(dest)
        .and_then(|pl| pl.tile.as_ref())
        .and_then(Value::as_array)
        .map(|a| tile_xy(a));
    let danger = host
        .db
        .places
        .get(dest)
        .and_then(|pl| pl.danger)
        .unwrap_or(1.0)
        .clamp(1.0, 4.0) as usize;
    let route_seasons = cur_lid_opt.and_then(|start| bfs_route_seasons(host, start, dest));
    let (seasons_needed, hazard_rate, cost_lt) = match route_seasons {
        Some(r_seas) => {
            let (_, hz_arr, _) = travel_speed_params(host.game_data.as_deref(), realm_idx);
            let seas = r_seas.ceil().clamp(1.0, 12.0) as u32;
            let hz = hz_arr.get(danger - 1).copied().unwrap_or(0.1) * 0.25;
            (seas, hz, 0.0)
        }
        None => match (cur_tile, dest_tile) {
            (Some(a), Some(b)) => {
                let dx = f64::from(a[0] - b[0]);
                let dy = f64::from(a[1] - b[1]);
                let tiles = (dx * dx + dy * dy).sqrt();
                let (speed, hz_arr, fly_drain) =
                    travel_speed_params(host.game_data.as_deref(), realm_idx);
                let seas = (tiles / (speed * 0.6)).ceil().clamp(1.0, 12.0) as u32;
                let hz = hz_arr.get(danger - 1).copied().unwrap_or(0.1) * 0.25;
                let lt = if realm_idx >= 1 {
                    (fly_drain * f64::from(seas) * 5.0).round()
                } else {
                    0.0
                };
                (seas, hz, lt)
            }
            _ => (1, 0.05, 0.0),
        },
    };
    if cost_lt > 0.0 {
        let pay = cost_lt.min(host.db.ledger.balance(&Holder::Player).max(0.0));
        if pay > 0.0 {
            let _ = host.db.ledger.burn(
                &Holder::Player,
                pay,
                &MoneyCause::Custom("travel_flight".to_owned()),
            );
        }
    }
    if seasons_needed <= 1 {
        let _ = host.db.set_person_location(pid, Some(dest));
        relocate_player_beasts(host, pid, dest);
    } else if let Some(p) = host.db.people.get_mut(pid) {
        p.extras.insert(
            "travel_job".to_owned(),
            json!({
                "dest_id": format!("l{}", dest.get()),
                "seasons_left": seasons_needed,
                "hazard_rate": hazard_rate,
            }),
        );
    }
    seasons_needed
}

/// Executes a real `Explore` action against hidden slots, tile secrets, relic lures, and herbs.
pub(crate) fn exec_explore_turn_verb(host: &mut SimHost) {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return;
    };
    let Some(lid) = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", &s))
    else {
        return;
    };
    let place_s = format!("l{}", lid.get());
    // 1. Pick up any dropped God Mode relic lure waiting at this place.
    let lure_id = host
        .db
        .items
        .iter()
        .find(|(_, it)| {
            it.lost == Some(true)
                && it.extras.get("place_id").and_then(Value::as_str) == Some(place_s.as_str())
                && it.extras.get("relic_lure").and_then(Value::as_bool) == Some(true)
        })
        .map(|(iid, _)| iid);
    if let Some(iid) = lure_id {
        if let Some(it) = host.db.items.get_mut(iid) {
            it.lost = Some(false);
        }
        let _ = host.db.set_item_owner(iid, Some(pid.to_string()));
        return;
    }

    // 2. Discover ONLY secrets local to the player's current place / region / nearby tiles.
    let (cur_reg, cur_tile_xy) = host.db.places.get(lid).map_or((String::new(), None), |pl| {
        (
            pl.region_id.clone().unwrap_or_default(),
            pl.tile
                .as_ref()
                .and_then(Value::as_array)
                .map(|a| tile_xy(a)),
        )
    });
    let cur_reg_num = cur_reg
        .strip_prefix('r')
        .and_then(|s| s.parse::<i64>().ok());
    let mut discovered_name: Option<String> = None;
    if let Some(ledgers) = host.db.world.w_world_ledgers.as_mut() {
        for bucket in ["hidden_slots", "tile_secrets"] {
            if discovered_name.is_some() {
                break;
            }
            if let Some(Value::Array(arr)) = ledgers.get_mut(&bucket.to_owned()) {
                for entry in arr.iter_mut() {
                    if entry.get("discovered").and_then(Value::as_bool) == Some(true) {
                        continue;
                    }
                    let local_place =
                        entry.get("place_id").and_then(Value::as_str) == Some(place_s.as_str());
                    let local_region = cur_reg_num.is_some_and(|rn| {
                        entry.get("region").and_then(Value::as_i64) == Some(rn)
                            || entry
                                .get("regions")
                                .and_then(Value::as_array)
                                .is_some_and(|rs| rs.iter().any(|v| v.as_i64() == Some(rn)))
                    });
                    let local_cand = entry
                        .get("candidates")
                        .and_then(Value::as_array)
                        .is_some_and(|cs| {
                            cur_tile_xy.is_some_and(|[cx, cy]| {
                                cs.iter().any(|c| {
                                    c.as_array().is_some_and(|a| {
                                        let [x, y] = tile_xy(a);
                                        (x - cx).abs() + (y - cy).abs() <= 16
                                    })
                                })
                            })
                        });
                    if !(local_place || local_region || local_cand) {
                        continue;
                    }
                    if f64::from(host.rng.randf()) < 0.15
                        && let Some(obj) = entry.as_object_mut()
                    {
                        obj.insert("discovered".to_owned(), Value::Bool(true));
                        discovered_name =
                            obj.get("name").and_then(Value::as_str).map(str::to_owned);
                        break;
                    }
                }
            }
        }
    }
    if let Some(name) = discovered_name {
        let k = "clues".to_owned();
        let mut clues = host
            .session
            .knowledge
            .get(&k)
            .cloned()
            .unwrap_or_else(|| Value::Array(Vec::new()));
        if let Value::Array(arr) = &mut clues {
            arr.push(json!({
                "id": format!("clue_{}_{}", host.year, host.season),
                "name": name,
                "place_id": place_s,
            }));
        }
        host.session.knowledge.insert(k, clues);
        if let Some(eid) = EventId::from_u32(host.db.alloc_id("events")) {
            host.db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(host.year),
                    season: i64::from(host.season),
                    event_type: Some("explore_discovery".to_owned()),
                    text: format!("Uncovered a hidden trace: {name}."),
                    news: Some(true),
                    people: vec![Value::String(pid.to_string())],
                    places: vec![Value::String(place_s)],
                    ..EventRecord::default()
                },
            );
        }
    }

    // 3. Otherwise roll for a real herb/material find per `session_actions.explore`.
    let (mat_chance, mat_qty_max) = host
        .game_data
        .as_deref()
        .and_then(|gd| gd.session_actions.sections.get("explore"))
        .map_or((0.4, 2_u32), |ex| {
            (
                ex.get("material_find_chance")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.4),
                ex.get("material_qty_max")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(2)
                    .max(1) as u32,
            )
        });
    if f64::from(host.rng.randf()) < mat_chance {
        let qty = 1 + host.rng.rand_bounded(mat_qty_max);
        let herb_id = host
            .db
            .places
            .get(lid)
            .and_then(|pl| pl.herb_site.as_ref())
            .and_then(|hs| hs.main_herb.clone())
            .or_else(|| {
                host.game_data.as_deref().and_then(|gd| {
                    gd.items_herbs
                        .herbs
                        .iter()
                        .next()
                        .map(|(_, _, h)| h.id.clone())
                })
            })
            .unwrap_or_else(|| "ngung_khi_thao".to_owned());
        let (name, val) = host
            .game_data
            .as_deref()
            .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb_id))
            .map_or_else(
                || (herb_id.clone(), 12.0),
                |h| (h.name.clone(), h.base_value.max(1.0)),
            );
        if let Some(iid) = ItemId::from_u32(host.db.alloc_id("items")) {
            host.db.upsert_item(
                iid,
                ItemRecord {
                    id: iid.to_string(),
                    template_id: Some(herb_id),
                    name: Some(name),
                    kind: Some("herb".to_owned()),
                    owner_id: Some(pid.to_string()),
                    qty: Some(f64::from(qty)),
                    value: Some(val),
                    ..ItemRecord::default()
                },
            );
        }
    }
}

/// Executes a real sect `Mission` scaled by `session_actions.mission` (LT, standing, contrib, injury).
pub(crate) fn exec_mission_turn_verb(host: &mut SimHost) {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return;
    };
    let Some((sid, realm_idx)) = host
        .db
        .people
        .get(pid)
        .and_then(|p| Some((p.parsed_sect_id()?, p.realm_index.clamp(0, 4) as usize)))
    else {
        return;
    };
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
    let pay = (base_income * scale).min(host.db.ledger.balance(&Holder::Sect(sid)).max(0.0));
    if pay > 0.0 {
        let _ = host.db.ledger.transfer(
            &Holder::Sect(sid),
            &Holder::Player,
            pay,
            &MoneyCause::Moved("mission".to_owned()),
        );
    }
    let _ = change_standing(&mut host.db, sid, pid, 2.0, 10.0 + (realm_idx as f64) * 5.0);
    if f64::from(host.rng.randf()) < injury_p
        && let Some(p) = host.db.people.get_mut(pid)
    {
        p.vitality = (p.vitality - loss_pct * 0.01).clamp(0.1, 1.0);
    }
}

/// Executes a real `DrawTalisman` using `gd.crafting_talismans`, burning ink LT and granting the item.
pub(crate) fn exec_draw_talisman_turn_verb(
    host: &mut SimHost,
    tpl_id: &str,
) -> Result<(), (&'static str, String)> {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return Err(("no_player", "no active character".to_owned()));
    };
    let Some(gd) = host.game_data.as_deref() else {
        return Err(("no_data", "game data not loaded".to_owned()));
    };
    let Some(tdef) = gd.crafting_talismans.talismans.get_by_key(tpl_id) else {
        return Err(("unknown_talisman", format!("unknown talisman '{tpl_id}'")));
    };
    let cfg = &gd.crafting_talismans.config;
    let ink_frac = cfg
        .get("ink_frac")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.44);
    let base_val = tdef
        .fields
        .get("base_value")
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0);
    let yield_base = tdef
        .fields
        .get("yield_base")
        .and_then(DataVal::as_f64)
        .unwrap_or(2.0);
    let diff = tdef
        .fields
        .get("difficulty")
        .and_then(DataVal::as_f64)
        .unwrap_or(45.0);
    let cost = (base_val * yield_base * ink_frac).max(2.0).round();
    if host.db.ledger.balance(&Holder::Player) + 1e-9 < cost {
        return Err((
            "insufficient_stones",
            format!("Need {cost:.0} LT for talisman ink."),
        ));
    }
    let _ = host.db.ledger.burn(
        &Holder::Player,
        cost,
        &MoneyCause::Custom("burn_craft".to_owned()),
    );
    let min_s = cfg
        .get("min_success")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.2);
    let max_s = cfg
        .get("max_success")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.95);
    let than_hon = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.thien_phu.as_ref())
        .map_or(50.0, |tp| tp.than_hon);
    let p_ok = (0.55 + (than_hon - diff) * 0.008).clamp(min_s, max_s);
    if f64::from(host.rng.randf()) <= p_ok
        && let Some(iid) = ItemId::from_u32(host.db.alloc_id("items"))
    {
        host.db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(tpl_id.to_owned()),
                name: Some(tdef.name_en.clone()),
                kind: Some("talisman".to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(yield_base.max(1.0)),
                tier: Some(host.db.people.get(pid).map_or(1, |p| p.realm_index.max(1))),
                value: Some(base_val),
                ..ItemRecord::default()
            },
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
    host.session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| host.db.people.get(pid))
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

fn bfs_route_seasons(host: &SimHost, start: PlaceId, dest: PlaceId) -> Option<f64> {
    if start == dest {
        return Some(0.0);
    }
    let mut visited = std::collections::BTreeSet::new();
    let mut queue = std::collections::VecDeque::new();
    visited.insert(start.get());
    queue.push_back((start, 0.0_f64));
    while let Some((cur, acc)) = queue.pop_front() {
        let Some(pl) = host.db.places.get(cur) else {
            continue;
        };
        for lk in &pl.links {
            let Some(next) = parse_prefixed_id::<PlaceId>("l", &lk.to) else {
                continue;
            };
            let next_cost = acc + lk.seasons.max(0.05);
            if next == dest {
                return Some(next_cost);
            }
            if visited.insert(next.get()) && next_cost <= 16.0 {
                queue.push_back((next, next_cost));
            }
        }
    }
    None
}

pub(crate) fn player_has_active_travel(host: &SimHost) -> bool {
    host.session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| host.db.people.get(pid))
        .is_some_and(|p| p.extras.contains_key("travel_job"))
}

fn travel_speed_params(gd: Option<&GameData>, realm_idx: usize) -> (f64, Vec<f64>, f64) {
    let Some(data) = gd else {
        return (54.0, vec![0.05, 0.12, 0.25, 0.4], 0.6);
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
        .unwrap_or(54.0);
    let sp = if realm_idx >= 1 {
        tr.speed
            .get("flight")
            .and_then(|f| f.get(realm_slug))
            .and_then(DataVal::as_f64)
            .unwrap_or(road_sp * 1.8)
    } else {
        road_sp
    };
    let drain = tr
        .config
        .get("flight_drain_per_season")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.6);
    (sp.max(10.0), tr.hazard_per_season.clone(), drain)
}

fn tile_xy(a: &[Value]) -> [i32; 2] {
    [
        a.first().and_then(Value::as_i64).unwrap_or(0) as i32,
        a.get(1).and_then(Value::as_i64).unwrap_or(0) as i32,
    ]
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
