//! NPC seasonal abode progression (`S6_abode`), pending upgrade application, and ruin placement/recycling.
//!
//! Extracted from `cave_abode.rs` (`RC03-P1-18`) to keep each module under the 780-LOC budget.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, RegionId, gmath};
use sim_data::{GameData, PlaceRecord, RealmDef};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use super::cave_abode::{
    cave_abode_config, grade_tier_index, map_works_subset, npc_roll, realm_budget_max, top_grade,
};

/// Reads Thổ purity from `linh_can` matching `cave_abode.gd:1310-1317`:
/// `elements.tho` when present, falling back to `variants.tho` only when absent, plus `road.tho`
/// (`RC6-03-P2-13`).
pub(super) fn person_tho_purity(p: &sim_data::PersonRecord) -> f64 {
    let Some(lc) = p.linh_can.as_ref() else {
        return 0.0;
    };
    let base = lc
        .get("elements")
        .and_then(|el| el.get("tho"))
        .and_then(Value::as_f64)
        .or_else(|| {
            lc.get("variants")
                .and_then(|v| v.get("tho"))
                .and_then(Value::as_f64)
        })
        .unwrap_or(0.0);
    let road = lc
        .get("road")
        .and_then(|r| r.get("tho"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    base + road
}

/// Bills seasonal cave-abode upkeep for the living player and fades grade after `grade_fade_seasons`
/// unpaid seasons (`RC6-03-P1-01`, mirroring `cave_abode.gd:268-293`).
fn player_abode_season(gd: &GameData, db: &mut WorldDb, realms: &[&RealmDef]) -> f64 {
    let cfg = cave_abode_config();
    let mw = map_works_subset();
    let fade = cfg.grade_fade_seasons.max(1);
    let max_rl = realms.len().saturating_sub(1) as i64;
    let player_pid = db.ledger.player_id().or_else(|| {
        db.living()
            .iter()
            .copied()
            .find(|&pid| db.people.get(pid).is_some_and(|p| p.alive && p.is_player))
    });
    let Some(pid) = player_pid else {
        return 0.0;
    };
    let Some((pid_s, home_s, realm_idx, tho, fallback_g, fallback_u)) =
        db.people.get(pid).and_then(|p| {
            if !p.alive {
                return None;
            }
            let h = p.home_id.as_deref().filter(|s| !s.is_empty())?;
            Some((
                p.id.clone(),
                h.to_owned(),
                p.realm_index.clamp(0, max_rl),
                person_tho_purity(p),
                p.abode_grade.unwrap_or(1).max(1),
                p.abode_unpaid.unwrap_or(0).max(0),
            ))
        })
    else {
        return 0.0;
    };
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", &home_s) else {
        return 0.0;
    };
    let Some((cur_g, prev_u, had_claim_season)) = db.places.get(pl_id).and_then(|pl| {
        if pl.kind.as_deref() != Some("abode") {
            return None;
        }
        let ab = pl.qi.as_ref()?.get("abode")?.as_object()?;
        if !matches!(
            ab.get("state").and_then(Value::as_str),
            Some("open" | "claimed")
        ) {
            return None;
        }
        let owner = ab.get("owner").and_then(Value::as_str).unwrap_or("");
        if !owner.is_empty() && owner != pid_s {
            return None;
        }
        let g = ab
            .get("grade")
            .and_then(Value::as_i64)
            .unwrap_or(fallback_g)
            .max(1);
        let u = ab
            .get("unpaid")
            .and_then(Value::as_i64)
            .unwrap_or(fallback_u)
            .max(0);
        let cs = ab
            .get("claim_season")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        Some((g, u, cs))
    }) else {
        return 0.0;
    };
    if had_claim_season {
        if let Some(pl) = db.places.get_mut(pl_id)
            && let Some(ab) = pl
                .qi
                .as_mut()
                .and_then(|q| q.get_mut("abode"))
                .and_then(Value::as_object_mut)
        {
            ab.remove("claim_season");
        }
        return 0.0;
    }

    let bud = realm_budget_max(Some(gd), realms, grade_tier_index(cur_g).min(max_rl));
    let _ = realm_idx;
    let cut = gmath::clamp_f64(tho * mw.tho_upkeep_cut_per_purity, 0.0, 0.9);
    let u_idx = (cur_g.clamp(1, cfg.upkeep_frac.len() as i64) - 1) as usize;
    let up = gmath::ceil(gmath::snappedf(
        bud * cfg.upkeep_frac[u_idx] * (1.0 - cut),
        0.000_001,
    ))
    .max(1.0);
    let holder = if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    };
    let mut next_g = cur_g;
    let mut next_u = 0_i64;
    let mut burned = 0.0;
    if db.ledger.balance(&holder) + 1e-9 >= up
        && let Ok(b) = db.ledger.burn(&holder, up, &MoneyCause::Abode)
    {
        burned = b;
    } else {
        next_u = prev_u + 1;
        if next_g > 1 && next_u >= fade {
            next_g -= 1;
            next_u = 0;
        }
    }
    if let Some(pl) = db.places.get_mut(pl_id)
        && let Some(ab) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("abode"))
            .and_then(Value::as_object_mut)
    {
        ab.insert("grade".to_owned(), json!(next_g));
        ab.insert("unpaid".to_owned(), json!(next_u));
    }
    if let Some(p) = db.people.get_mut(pid) {
        p.abode_grade = Some(next_g);
        p.abode_unpaid = Some(next_u);
    }
    burned
}

/// Applies queued `abode.pending` upgrades on claimed abodes at the start of the next season.
fn apply_pending_upgrades(db: &mut WorldDb) {
    let place_ids: Vec<PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    for pl_id in place_ids {
        let Some((pending_g, owner_s)) = db.places.get(pl_id).and_then(|pl| {
            let ab = pl.qi.as_ref()?.get("abode")?.as_object()?;
            if !matches!(
                ab.get("state").and_then(Value::as_str),
                Some("open" | "claimed")
            ) {
                return None;
            }
            let pg = ab.get("pending").and_then(Value::as_i64).unwrap_or(0);
            if pg <= 0 {
                return None;
            }
            let owner = ab
                .get("owner")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            Some((pg, owner))
        }) else {
            continue;
        };
        if let Some(pl) = db.places.get_mut(pl_id)
            && let Some(ab) = pl
                .qi
                .as_mut()
                .and_then(|q| q.get_mut("abode"))
                .and_then(Value::as_object_mut)
        {
            ab.insert("grade".to_owned(), json!(pending_g));
            ab.insert("pending".to_owned(), json!(0));
        }
        if let Ok(pid) = owner_s.parse::<PersonId>()
            && let Some(p) = db.people.get_mut(pid)
        {
            p.abode_grade = Some(pending_g);
            p.abode_unpaid = Some(0);
        }
    }
}

/// Finds a free tile near `(cx, cy)` within `1..=radius` avoiding occupied place tiles.
fn find_free_ruin_tile(
    cx: i64,
    cy: i64,
    radius: i64,
    taken: &OrdMap<(i64, i64), bool>,
) -> Option<(i64, i64)> {
    let r_max = radius.max(1);
    for r in 1..=r_max {
        for dx in -r..=r {
            if dx.abs() == r {
                for dy in -r..=r {
                    let tx = cx + dx;
                    let ty = cy + dy;
                    if tx >= 0 && ty >= 0 && !taken.contains_key(&(tx, ty)) {
                        return Some((tx, ty));
                    }
                }
            } else {
                for dy in [-r, r] {
                    let tx = cx + dx;
                    let ty = cy + dy;
                    if tx >= 0 && ty >= 0 && !taken.contains_key(&(tx, ty)) {
                        return Some((tx, ty));
                    }
                }
            }
        }
    }
    None
}

struct RuinPlaceReq<'a> {
    dead_pid_s: &'a str,
    near_s: &'a str,
    grade: i64,
    realm_idx: i64,
    abs_season: i64,
    ruin_cap: usize,
    search_radius: i64,
}

fn json_refs_place(v: &Value, pl_id_s: &str) -> bool {
    match v {
        Value::String(s) => s == pl_id_s,
        Value::Array(arr) => arr.iter().any(|el| json_refs_place(el, pl_id_s)),
        Value::Object(map) => map.values().any(|val| json_refs_place(val, pl_id_s)),
        _ => false,
    }
}

/// Returns `true` when an expired NPC ruin place has zero live or persisted references
/// and can be removed via [`WorldDb::remove_place`] (`RC-W3R5-03`).
fn is_ruin_place_unreferenced(
    db: &WorldDb,
    pl_id: PlaceId,
    pl_id_s: &str,
    living_homes: &OrdMap<String, ()>,
) -> bool {
    let has_str = |v: &Value, keys: &[&str]| {
        keys.iter()
            .any(|k| v.get(*k).and_then(Value::as_str) == Some(pl_id_s))
    };
    let basic_ref = !db.by_place(pl_id).is_empty()
        || living_homes.contains_key(pl_id_s)
        || !db.items_by_owner(pl_id_s).is_empty()
        || db.great_projects.contains_key(pl_id_s)
        || db.quest_boards.contains_key(pl_id_s)
        || db.auctions.iter().any(|(_, a)| a.place_id == pl_id_s)
        || db
            .places
            .iter()
            .any(|(oid, other)| oid != pl_id && other.links.iter().any(|l| l.to == pl_id_s));
    if basic_ref {
        return false;
    }
    let person_ref = db.people.iter().any(|(_, p)| {
        p.location_id.as_deref() == Some(pl_id_s)
            || p.home_id.as_deref() == Some(pl_id_s)
            || p.birthplace.as_deref() == Some(pl_id_s)
            || p.extras.get("death_place_id").and_then(Value::as_str) == Some(pl_id_s)
            || p.agent
                .as_ref()
                .and_then(|a| a.get("travel"))
                .is_some_and(|tr| has_str(tr, &["dest", "dest_id", "origin", "origin_id"]))
    });
    let quest_ref = db.quests.values().any(|q| {
        [
            "place_id",
            "target_place_id",
            "location_id",
            "origin_place_id",
        ]
        .iter()
        .any(|k| q.fields.get(*k).and_then(Value::as_str) == Some(pl_id_s))
            || ["stages", "scopes"].iter().any(|k| {
                q.fields
                    .get(*k)
                    .is_some_and(|v| json_refs_place(v, pl_id_s))
            })
    });
    let es_ref = db.event_store.stories.values().any(|st| {
        st.extras.get("place_id").and_then(Value::as_str) == Some(pl_id_s)
            || json_refs_place(&st.scopes, pl_id_s)
    }) || db
        .event_store
        .followups
        .values()
        .any(|fu| fu.hook_place_id == pl_id_s || json_refs_place(&fu.scopes, pl_id_s))
        || db
            .event_store
            .flags
            .values()
            .any(|fl| fl.scope_id == pl_id_s);
    if person_ref || quest_ref || es_ref {
        return false;
    }
    let arc_ref = db.world.w_npc_arcs.as_ref().is_some_and(|arcs_map| {
        ["active", "arcs"].iter().any(|k| {
            arcs_map
                .get(*k)
                .and_then(Value::as_array)
                .is_some_and(|arr| {
                    arr.iter().any(|ad| {
                        crate::pruning::is_active_npc_arc(ad)
                            && (has_str(ad, &["place_id", "target_place_id", "origin_place_id"])
                                || ad.get("roles").is_some_and(|r| json_refs_place(r, pl_id_s)))
                    })
                })
        })
    });
    let ledger_ref = db.world.w_world_ledgers.as_ref().is_some_and(|wl| {
        wl.get("ruins")
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|e| has_str(e, &["place_id"])))
            || wl
                .get("open_tournament_meta")
                .is_some_and(|m| has_str(m, &["place_id"]))
    });
    if arc_ref || ledger_ref {
        return false;
    }
    let val_matches = |v: &Value| {
        v.as_str() == Some(pl_id_s) || v.get("id").and_then(Value::as_str) == Some(pl_id_s)
    };
    !db.events.iter().any(|(_, ev)| {
        ev.place.as_ref().is_some_and(&val_matches)
            || ev.from_place.as_ref().is_some_and(&val_matches)
            || ev.places.iter().any(&val_matches)
            || ev
                .data
                .as_ref()
                .is_some_and(|d| has_str(d, &["place_id", "place"]))
    })
}

/// Places or recycles an NPC ruin near the dead hermit's last abode/location, registering new ruins
/// in `region.places`, preserving `abode.owner = dead_npc_id`, populating `province_id` and
/// `ruin_cache`, and deleting unreferenced expired ruins without spurious `places_tile_epoch` bumps.
fn place_or_recycle_ruin(
    db: &mut WorldDb,
    req: RuinPlaceReq<'_>,
    taken: &mut OrdMap<(i64, i64), bool>,
    ruins: &mut Vec<(i64, String, PlaceId)>,
    living_homes: &OrdMap<String, ()>,
) {
    let RuinPlaceReq {
        dead_pid_s,
        near_s,
        grade,
        realm_idx,
        abs_season,
        ruin_cap,
        search_radius,
    } = req;
    let Some((seed_x, seed_y, reg_opt, seed_prov_opt, continent_id, density, danger, shares)) =
        parse_prefixed_id::<PlaceId>("l", near_s)
            .and_then(|pl_id| db.places.get(pl_id))
            .and_then(|p| {
                let arr = p.tile.as_ref()?.as_array()?;
                let tx = arr.first()?.as_i64()?;
                let ty = arr.get(1)?.as_i64()?;
                let sh =
                    p.qi.as_ref()
                        .and_then(|q| q.get("shares"))
                        .cloned()
                        .unwrap_or_else(|| json!({}));
                Some((
                    tx,
                    ty,
                    p.region_id.clone(),
                    p.province_id.clone(),
                    p.continent_id,
                    p.density.unwrap_or(1.0),
                    p.danger,
                    sh,
                ))
            })
    else {
        return;
    };
    let prov_opt = seed_prov_opt.filter(|s| !s.is_empty()).or_else(|| {
        let reg = reg_opt.as_deref()?;
        db.provinces
            .iter()
            .find(|(_, pv)| pv.region_id == reg)
            .map(|(_, pv)| pv.id.clone())
    });
    let Some((rx, ry)) = find_free_ruin_tile(seed_x, seed_y, search_radius, taken) else {
        return;
    };
    let dead_name = dead_pid_s
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .map_or_else(|| dead_pid_s.to_owned(), |p| p.name.clone());
    let ruin_cache = json!({
        "owner_id": dead_pid_s,
        "grade": grade,
        "realm_index": realm_idx,
        "ruin_season": abs_season,
    });
    let mut extras = OrdMap::new();
    extras.insert("npc_ruin".to_owned(), Value::Bool(true));
    extras.insert("ruin_season".to_owned(), json!(abs_season));
    extras.insert("ruin_cache".to_owned(), ruin_cache);

    let make_record = |id_s: String| PlaceRecord {
        id: id_s,
        name: format!("Abandoned Abode of {dead_name}"),
        place_type: Some("dong_phu".to_owned()),
        kind: Some("abode".to_owned()),
        tile: Some(json!([rx, ry])),
        region_id: reg_opt.clone(),
        province_id: prov_opt.clone(),
        continent_id,
        density: Some(density),
        danger,
        market: Some(false),
        owner_key: Some(Value::String(dead_pid_s.to_owned())),
        qi: Some(json!({
            "shares": shares,
            "home_array_density": 0.0,
            "layer1": {},
            "abode": {
                "owner": dead_pid_s,
                "grade": grade,
                "unpaid": 0,
                "pending": 0,
                "state": "ruin",
                "npc_ruin": true,
                "ruin_season": abs_season,
                "home_array_density": 0.0,
                "order": [],
                "dormant": [],
            },
        })),
        extras,
        ..PlaceRecord::default()
    };

    if ruins.len() >= ruin_cap && !ruins.is_empty() {
        ruins.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
        // Retire oldest UNOCCUPIED ruin without overwriting its `PlaceId`/tile in place (`RC6-03-P2-15`).
        // Delete unreferenced expired ruins cleanly from `db.places`; otherwise mark expired in place
        // (without touching `tile` or bumping `places_tile_epoch`).
        let recycle_idx = ruins.iter().position(|(_, rid_s, pl_id)| {
            db.by_place(*pl_id).is_empty() && !living_homes.contains_key(rid_s.as_str())
        });
        if let Some(idx) = recycle_idx {
            let (_, old_id_s, old_pl_id) = ruins.remove(idx);
            if let Some(old_pl) = db.places.get(old_pl_id)
                && let Some(arr) = old_pl.tile.as_ref().and_then(Value::as_array)
                && let (Some(ox), Some(oy)) = (
                    arr.first().and_then(Value::as_i64),
                    arr.get(1).and_then(Value::as_i64),
                )
            {
                taken.shift_remove(&(ox, oy));
            }
            let old_reg = db.places.get(old_pl_id).and_then(|p| p.region_id.clone());
            if let Some(old_r) = old_reg.as_deref().and_then(|s| s.parse::<RegionId>().ok())
                && let Some(r) = db.regions.get_mut(old_r)
            {
                r.places.retain(|id| id != &old_id_s);
            }
            if is_ruin_place_unreferenced(db, old_pl_id, &old_id_s, living_homes) {
                let _ = db.remove_place(old_pl_id);
            } else {
                db.mutate_place(old_pl_id, |retired| {
                    retired.hidden = Some(true);
                    if let Some(ab) = retired
                        .qi
                        .as_mut()
                        .and_then(|q| q.get_mut("abode"))
                        .and_then(Value::as_object_mut)
                    {
                        ab.insert("state".to_owned(), Value::String("expired".to_owned()));
                    }
                });
            }
        } else {
            return;
        }
    }

    let new_raw = db.alloc_id("places");
    let Some(new_pl_id) = PlaceId::from_u32(new_raw) else {
        return;
    };
    let new_id_s = format!("l{new_raw}");
    db.upsert_place(new_pl_id, make_record(new_id_s.clone()));
    if let Some(rid) = reg_opt.as_deref().and_then(|s| s.parse::<RegionId>().ok())
        && let Some(reg) = db.regions.get_mut(rid)
        && !reg.places.contains(&new_id_s)
    {
        reg.places.push(new_id_s.clone());
    }
    taken.insert((rx, ry), true);
    ruins.push((abs_season, new_id_s, new_pl_id));
}

/// Executes `S6_abode` (`CaveAbode.npc_season`), billing player abode upkeep/fade, applying
/// pending upgrades, spawning/recycling hermit ruins on free tiles, and routing burns through `MoneyLedger`.
pub fn npc_season(gd: &GameData, db: &mut WorldDb, seed_s: &str, abs_season: i64) -> f64 {
    let cfg = cave_abode_config();
    let mw = map_works_subset();
    let realms: Vec<&RealmDef> = gd.realms.iter().map(|(_, _, r)| r).collect();
    let max_rl = realms.len().saturating_sub(1) as i64;
    let mut total_burned = player_abode_season(gd, db, &realms);
    apply_pending_upgrades(db);

    let mut taken: OrdMap<(i64, i64), bool> = OrdMap::new();
    let mut ruins: Vec<(i64, String, PlaceId)> = Vec::new();
    let mut expired_ruins: Vec<(PlaceId, String, Option<String>)> = Vec::new();
    for (pl_id, pl) in db.places.iter() {
        if pl.hidden != Some(true)
            && let Some(arr) = pl.tile.as_ref().and_then(Value::as_array)
            && let (Some(tx), Some(ty)) = (
                arr.first().and_then(Value::as_i64),
                arr.get(1).and_then(Value::as_i64),
            )
        {
            taken.insert((tx, ty), true);
        }
        let is_npc_ruin_place = pl.kind.as_deref() == Some("abode")
            && (pl
                .extras
                .get("npc_ruin")
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || pl
                    .qi
                    .as_ref()
                    .and_then(|q| q.get("abode"))
                    .and_then(|ab| ab.get("npc_ruin"))
                    .and_then(Value::as_bool)
                    .unwrap_or(false));
        let abode_state = pl
            .qi
            .as_ref()
            .and_then(|q| q.get("abode"))
            .and_then(|ab| ab.get("state"))
            .and_then(Value::as_str);
        if is_npc_ruin_place && abode_state == Some("ruin") {
            let rs = pl
                .extras
                .get("ruin_season")
                .and_then(Value::as_i64)
                .or_else(|| {
                    pl.qi
                        .as_ref()
                        .and_then(|q| q.get("abode"))
                        .and_then(|ab| ab.get("ruin_season"))
                        .and_then(Value::as_i64)
                })
                .unwrap_or(0);
            ruins.push((rs, pl.id.clone(), pl_id));
        } else if is_npc_ruin_place && pl.hidden == Some(true) && abode_state == Some("expired") {
            expired_ruins.push((pl_id, pl.id.clone(), pl.region_id.clone()));
        }
    }

    let mut living_homes: OrdMap<String, ()> = OrdMap::new();
    for &pid in db.living() {
        if let Some(h) = db
            .people
            .get(pid)
            .and_then(|p| p.home_id.as_deref())
            .filter(|s| !s.is_empty())
        {
            living_homes.insert(h.to_owned(), ());
        }
    }
    for (pl_id, pl_id_s, reg_opt) in expired_ruins {
        if is_ruin_place_unreferenced(db, pl_id, &pl_id_s, &living_homes) {
            if let Some(rid) = reg_opt.as_deref().and_then(|s| s.parse::<RegionId>().ok())
                && let Some(r) = db.regions.get_mut(rid)
            {
                r.places.retain(|id| id != &pl_id_s);
            }
            let _ = db.remove_place(pl_id);
        }
    }

    // Track living sectless hermits; dead tracked hermits at `>= ruin_min_grade` form ruins.
    let mut tracked_map: OrdMap<String, i64> = OrdMap::new();
    let mut dead_ruins: Vec<(String, String, i64, i64)> = Vec::new();
    if let Some(w_rec) = db.world.w_abode_npcs.as_ref()
        && let Some(tr) = w_rec.get("tracked").and_then(Value::as_object)
    {
        for (pid_s, gv) in tr {
            let g = gv.as_i64().unwrap_or(1);
            let person_opt = pid_s
                .parse::<PersonId>()
                .ok()
                .and_then(|pid| db.people.get(pid));
            let is_alive = person_opt.is_some_and(|p| p.alive);
            let keep = person_opt.is_some_and(|p| {
                p.alive
                    && !p.is_player
                    && !p.is_beast
                    && p.sect_id.as_deref().is_none_or(str::is_empty)
            });
            if keep {
                tracked_map.insert(pid_s.clone(), g);
            } else if !is_alive && g >= cfg.ruin_min_grade {
                let near_s = person_opt
                    .and_then(|p| {
                        p.home_id
                            .as_deref()
                            .filter(|s| !s.is_empty())
                            .or_else(|| p.location_id.as_deref().filter(|s| !s.is_empty()))
                            .map(str::to_owned)
                    })
                    .unwrap_or_default();
                let r_idx = person_opt.map_or(0, |p| p.realm_index);
                dead_ruins.push((pid_s.clone(), near_s, g, r_idx));
            }
        }
    }
    dead_ruins.sort_by(|a, b| a.0.cmp(&b.0));
    for (dead_pid_s, near_s, g, r_idx) in dead_ruins {
        if !near_s.is_empty() {
            place_or_recycle_ruin(
                db,
                RuinPlaceReq {
                    dead_pid_s: &dead_pid_s,
                    near_s: &near_s,
                    grade: g,
                    realm_idx: r_idx,
                    abs_season,
                    ruin_cap: cfg.ruin_cap,
                    search_radius: cfg.ruin_search_radius,
                },
                &mut taken,
                &mut ruins,
                &living_homes,
            );
        }
    }

    let living_ids: Vec<PersonId> = db.living().to_vec();
    let fade = cfg.grade_fade_seasons.max(1);
    let min_g = cfg.ruin_min_grade;

    for pid in living_ids {
        let Some((pid_s, prev_g, prev_u, realm_idx, tho)) = db.people.get(pid).and_then(|p| {
            if !p.alive
                || p.is_player
                || p.is_beast
                || p.sect_id.as_deref().is_some_and(|s| !s.is_empty())
            {
                return None;
            }
            let tho_val = person_tho_purity(p);
            Some((
                p.id.clone(),
                p.abode_grade.unwrap_or(1).max(1),
                p.abode_unpaid.unwrap_or(0).max(0),
                p.realm_index.clamp(0, max_rl),
                tho_val,
            ))
        }) else {
            continue;
        };

        let up_bud = realm_budget_max(Some(gd), &realms, grade_tier_index(prev_g).min(max_rl));
        let purse = db.ledger.balance(&Holder::Npc(pid));
        let cut = gmath::clamp_f64(tho * mw.tho_upkeep_cut_per_purity, 0.0, 0.9);
        let u_idx = (prev_g.clamp(1, cfg.upkeep_frac.len() as i64) - 1) as usize;
        let up = gmath::ceil(gmath::snappedf(
            up_bud * cfg.upkeep_frac[u_idx] * (1.0 - cut),
            0.000_001,
        ))
        .max(1.0);

        // Bill current-grade upkeep `up` (not `g + 1`) on the season `raise_cost` is paid (`cave_abode.gd:844-846`).
        let mut g = prev_g;
        let mut raise_cost = 0.0;
        if g < top_grade(realm_idx) {
            let next_g = g + 1;
            let frac = cfg
                .grade_cost_frac
                .get(&next_g.to_string())
                .copied()
                .unwrap_or(0.0);
            let raise_bud =
                realm_budget_max(Some(gd), &realms, grade_tier_index(next_g).min(max_rl));
            let next_cost = gmath::round(raise_bud * frac);
            // Require `purse >= raise_cost + up` so upgrade and `abode_unpaid` never fire together.
            if purse >= next_cost * cfg.npc_reserve_mult
                && purse >= next_cost + up
                && npc_roll(seed_s, &pid_s, abs_season) < cfg.npc_raise_p
            {
                raise_cost = next_cost;
            }
        }

        let eff_up = up;

        let mut pay = raise_cost;
        let mut new_u = 0i64;
        if purse - raise_cost >= eff_up {
            pay += eff_up;
        } else {
            new_u = prev_u + 1;
            if g > 1 && new_u >= fade {
                g -= 1;
                new_u = 0;
            }
        }
        if raise_cost > 0.0 {
            g += 1;
        }

        if let Some(p_mut) = db.people.get_mut(pid) {
            p_mut.abode_grade = Some(g);
            p_mut.abode_unpaid = Some(new_u);
        }
        if g >= min_g {
            tracked_map.insert(pid_s, g);
        } else {
            tracked_map.shift_remove(&pid_s);
        }

        if pay > 0.0 {
            let actual = pay.min(purse);
            if actual > 0.0
                && let Ok(burned) = db
                    .ledger
                    .burn(&Holder::Npc(pid), actual, &MoneyCause::Abode)
            {
                total_burned += burned;
            }
        }
    }

    let mut tracked_json = serde_json::Map::new();
    for (k, v) in tracked_map.iter() {
        tracked_json.insert(k.clone(), json!(*v));
    }
    let mut w_rec = db.world.w_abode_npcs.take().unwrap_or_default();
    w_rec.insert("id".to_owned(), Value::String("w_abode_npcs".to_owned()));
    w_rec.insert("tracked".to_owned(), Value::Object(tracked_json));
    db.world.w_abode_npcs = Some(w_rec);

    total_burned
}
