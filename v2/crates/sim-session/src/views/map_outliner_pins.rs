//! Outliner pin resolvers for beasts, insect colonies, and abode/sect/province/GP works
//! split from `views/map_outliner.rs` (`<= 780` LOC, `T-108`).

use serde_json::Value;
use sim_api::OutlinerEntry;
use sim_core::{OrdMap, PersonId, ProvinceId, SectId};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use super::super::{can_see_npc_agency, is_fogged_place, lookup_place_tile};
use super::{OutlinerCtx, route_eta_seasons};
use crate::views::{Lang, beast_loyalty, resolve_abs_season, resolve_portrait_path_with_data};

pub(super) fn gp_stage_count(gd: Option<&GameData>, gp: &sim_data::GreatProjectRecord) -> i32 {
    gd.and_then(|d| d.great_projects.kinds.get_by_key(&gp.kind))
        .map(|k| k.stages.len() as i32)
        .filter(|&n| n > 0)
        .unwrap_or_else(|| (gp.stage as i32).max(1))
}

pub(super) fn resolve_quest_title(
    fields: &OrdMap<String, Value>,
    tpl: Option<&sim_data::QuestTemplateDef>,
    fallback: &str,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> String {
    let pick = |v: Option<&Value>| {
        v.and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    if let Some(data) = gd {
        let is_evergreen = fields.get("template_id").and_then(Value::as_str)
            == Some("evergreen_beast_tide_defense");
        if Lang::of(locale) != Lang::Vi || is_evergreen {
            let mut map = serde_json::Map::with_capacity(fields.len());
            for (k, v) in fields.iter() {
                map.insert(k.clone(), v.clone());
            }
            sim_story::quests::localize_quest_json(&mut map, db, data, locale);
            if let Some(t) = pick(map.get("title")).or_else(|| pick(map.get("name"))) {
                return t;
            }
        }
    }
    pick(fields.get("title"))
        .or_else(|| pick(fields.get("name")))
        .or_else(|| {
            tpl.map(|t| t.name.trim())
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .unwrap_or_else(|| fallback.to_owned())
}

pub(super) fn resolve_quest_place_id(
    fields: &OrdMap<String, Value>,
    stage_idx: usize,
    ctx: &OutlinerCtx<'_>,
    abs_s: i64,
) -> Option<String> {
    let non_empty = |v: Option<&Value>| {
        v.and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    let stage_val = fields
        .get("stages")
        .and_then(Value::as_array)
        .and_then(|arr| arr.get(stage_idx));
    if let Some(st) = stage_val {
        if let Some(p) = non_empty(st.get("place_id"))
            .or_else(|| non_empty(st.get("target_place_id")))
            .or_else(|| non_empty(st.get("place")))
        {
            return Some(p);
        }
        if let Some(tid) = non_empty(st.get("target_id"))
            && let Ok(npid) = tid.parse::<PersonId>()
            && let Some(npc) = ctx.db.people.get(npid)
            && npc.alive
            && (ctx.is_observer
                || can_see_npc_agency(npc, ctx.session, ctx.db, ctx.game_data, abs_s))
            && let Some(loc) = npc
                .location_id
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
        {
            return Some(loc.to_owned());
        }
    }
    non_empty(fields.get("target_place_id")).or_else(|| non_empty(fields.get("place_id")))
}

pub(super) fn resolve_beast_pin(
    pin: &str,
    raw_id: &str,
    ctx: &OutlinerCtx<'_>,
) -> Option<OutlinerEntry> {
    let pid = raw_id.trim().parse::<PersonId>().ok()?;
    let beast = ctx.db.people.get(pid)?;
    if !beast.is_beast {
        return None;
    }
    Some(resolve_beast_entry(pin, beast, ctx))
}

pub(super) fn resolve_beast_entry(
    pin: &str,
    b: &PersonRecord,
    ctx: &OutlinerCtx<'_>,
) -> OutlinerEntry {
    let player_id = ctx.session.player_id.trim();
    let owned_by_player = !player_id.is_empty() && b.owner_id.as_deref() == Some(player_id);
    let seen = ctx.is_observer
        || owned_by_player
        || can_see_npc_agency(
            b,
            ctx.session,
            ctx.db,
            ctx.game_data,
            resolve_abs_season(ctx.session, ctx.db),
        );
    if !seen {
        return OutlinerEntry {
            pin_id: pin.to_owned(),
            kind: "beast".to_owned(),
            title: Lang::of(ctx.locale).pick("???", "???", "？？？").to_owned(),
            subtitle: None,
            tile: None,
            stage: None,
            stage_count: None,
            seasons_left: None,
            alive: None,
            attitude: None,
            urgent: false,
            portrait_path: None,
            eta_seasons: None,
            place_id: None,
            status_tag: None,
        };
    }
    let loy = beast_loyalty(b).round() as i32;
    let injured_rem = b.injured_seasons.unwrap_or(0);
    let injured = injured_rem > 0 || b.injured_this_season == Some(true);
    let urgent = !b.alive || injured || loy < 25;
    let status_tag = if !b.alive {
        "dead"
    } else if injured {
        "injured"
    } else if loy < 25 {
        "low_loyalty"
    } else if b.active_in_combat.unwrap_or(true) {
        "active"
    } else {
        "stabled"
    };
    let explicit_loc = b
        .location_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let (place_id, tile) = if let Some(raw) = explicit_loc {
        let t = lookup_place_tile(Some(raw), ctx.place_tiles);
        (t.map(|_| raw.to_owned()), t)
    } else if owned_by_player
        && !is_fogged_place(ctx.anchors.player_loc.as_deref(), ctx.db, ctx.place_tiles)
    {
        (ctx.anchors.player_loc.clone(), ctx.anchors.player_tile)
    } else {
        (None, None)
    };
    let eta_seasons = if tile.is_some() || place_id.is_some() {
        route_eta_seasons(ctx.anchors, place_id.as_deref(), tile)
    } else {
        None
    };
    let species = b
        .species
        .as_deref()
        .or(b.family_id.as_deref())
        .unwrap_or("spirit_beast");
    let subtitle = format!(
        "{} · {} {loy}",
        species.replace('_', " "),
        Lang::of(ctx.locale).pick("Loyalty", "Trung thành", "忠诚"),
    );
    let display_title = b
        .nickname
        .as_deref()
        .or_else(|| b.extras.get("nickname").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map_or_else(|| b.name.clone(), str::to_owned);
    OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: "beast".to_owned(),
        title: display_title,
        subtitle: Some(subtitle),
        tile,
        stage: Some(b.stage as i32),
        stage_count: Some(4),
        seasons_left: (injured_rem > 0).then_some(injured_rem as i32),
        alive: Some(b.alive),
        attitude: Some(loy),
        urgent,
        portrait_path: resolve_portrait_path_with_data(b, ctx.db, ctx.game_data),
        eta_seasons,
        place_id,
        status_tag: Some(status_tag.to_owned()),
    }
}

pub(super) fn resolve_colony_pin(
    pin: &str,
    key: &str,
    allow_numeric_index: bool,
    ctx: &OutlinerCtx<'_>,
) -> Option<OutlinerEntry> {
    let pid = ctx.session.player_id.parse::<PersonId>().ok()?;
    let player = ctx.db.people.get(pid)?;
    let clean = key.trim();
    if clean.is_empty() {
        return None;
    }
    let matches_colony = |i: usize, map_key: Option<&str>, c: &Value| -> bool {
        let explicit_id = c
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty());
        map_key == Some(clean)
            || explicit_id == Some(clean)
            || (explicit_id.is_none() && format!("col_{i}") == clean)
            || c.get("species_id").and_then(Value::as_str) == Some(clean)
            || (allow_numeric_index && clean.parse::<usize>().ok() == Some(i))
    };
    let (idx, col): (usize, &Value) = match player.insect_colonies.as_ref()? {
        Value::Array(arr) => arr
            .iter()
            .enumerate()
            .find(|(i, c)| matches_colony(*i, None, c))?,
        Value::Object(map) => {
            let mut entries: Vec<(&str, &Value)> =
                map.iter().map(|(k, v)| (k.as_str(), v)).collect();
            entries.sort_by_key(|(k, _)| *k);
            entries
                .into_iter()
                .enumerate()
                .find(|(i, (k, c))| matches_colony(*i, Some(*k), c))
                .map(|(i, (_, c))| (i, c))?
        }
        _ => return None,
    };
    let species = col
        .get("species_id")
        .or_else(|| col.get("species"))
        .or_else(|| col.get("family_id"))
        .and_then(Value::as_str)
        .unwrap_or("spirit_insect");
    let lang = Lang::of(ctx.locale);
    let catalog_name = ctx
        .game_data
        .and_then(|gd| gd.creatures_linh_trung.config.get("species")?.as_map())
        .and_then(|m| m.get(species))
        .and_then(|s| {
            let pick = |k: &str| s.get(k).and_then(DataVal::as_str).filter(|v| !v.is_empty());
            match lang {
                Lang::Vi => pick("name_vi").or_else(|| pick("name")),
                Lang::Zh => pick("name_zh")
                    .or_else(|| pick("zh_name"))
                    .or_else(|| pick("name")),
                Lang::En => pick("name_en").or_else(|| pick("name")),
            }
        })
        .map(str::to_owned);
    let title = col
        .get("name")
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .map(str::to_owned)
        .or(catalog_name)
        .unwrap_or_else(|| format!("Swarm #{}", idx + 1));
    let pop = col
        .get("population")
        .or_else(|| col.get("count"))
        .and_then(Value::as_i64)
        .unwrap_or(10) as i32;
    let dormant = col.get("dormant").and_then(Value::as_bool) == Some(true)
        || col.get("mode").and_then(Value::as_str) == Some("dormant");
    let deployed = if dormant {
        false
    } else if let Some(dc) = col.get("deploy_count").and_then(Value::as_i64) {
        dc > 0
    } else {
        col.get("deployed").and_then(Value::as_bool) == Some(true)
            || col.get("active").and_then(Value::as_bool) == Some(true)
    };
    let dormant_seasons = col
        .get("dormant_seasons")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let heirloom_locked = col.get("heirloom_locked").and_then(Value::as_bool) == Some(true);
    let grace = ctx
        .game_data
        .and_then(|gd| gd.creatures_linh_trung.config.get("dormant_grace_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(8)
        .max(1);
    let decaying = dormant && !heirloom_locked && dormant_seasons >= grace;
    let urgent = pop <= 3 || decaying;
    let status_tag = if pop <= 0 {
        "depleted"
    } else if decaying {
        "decaying"
    } else if dormant {
        "dormant"
    } else if deployed {
        "deployed"
    } else {
        "breeding"
    };
    let seasons_left =
        (dormant && !decaying && !heirloom_locked).then(|| (grace - dormant_seasons) as i32);
    let (place_id, tile) = if deployed {
        (ctx.anchors.player_loc.clone(), ctx.anchors.player_tile)
    } else {
        (
            ctx.anchors
                .abode_place_id
                .clone()
                .or_else(|| ctx.anchors.player_loc.clone()),
            ctx.anchors.abode_tile.or(ctx.anchors.player_tile),
        )
    };
    let eta_seasons = route_eta_seasons(ctx.anchors, place_id.as_deref(), tile);
    Some(OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: "colony".to_owned(),
        title,
        subtitle: Some(format!("{pop} · {status_tag}")),
        tile,
        stage: None,
        stage_count: None,
        seasons_left,
        alive: Some(pop > 0),
        attitude: None,
        urgent,
        portrait_path: None,
        eta_seasons,
        place_id,
        status_tag: Some(status_tag.to_owned()),
    })
}

pub(super) fn is_province_building_pin(pin: &str) -> bool {
    let parts: Vec<&str> = pin.split([':', '|']).collect();
    match parts.as_slice() {
        [p, _] => parse_prefixed_id::<ProvinceId>("v", p).is_some(),
        [p, _, idx] => {
            parse_prefixed_id::<ProvinceId>("v", p).is_some() && idx.parse::<usize>().is_ok()
        }
        _ => false,
    }
}

pub(super) fn resolve_work_pin(
    pin: &str,
    key: &str,
    ctx: &OutlinerCtx<'_>,
) -> Option<OutlinerEntry> {
    let clean = key.trim();
    if let Some(gp) = ctx
        .db
        .great_projects
        .get(clean)
        .or_else(|| ctx.db.great_projects.values().find(|g| g.id == clean))
    {
        if is_fogged_place(Some(&gp.place_id), ctx.db, ctx.place_tiles) {
            return None;
        }
        let tile = lookup_place_tile(Some(&gp.place_id), ctx.place_tiles);
        let place_id = tile.map(|_| gp.place_id.clone());
        let urgent = gp.damaged_stage > 0 || gp.unpaid_seasons > 0;
        let status_tag = if gp.damaged_stage > 0 {
            "damaged"
        } else if gp.unpaid_seasons > 0 {
            "unpaid"
        } else if gp.work_phase == "completed" {
            "completed"
        } else {
            "building"
        };
        let title = gp
            .custom_name_en
            .clone()
            .filter(|s| !s.trim().is_empty())
            .unwrap_or_else(|| gp.kind.replace('_', " "));
        let max_stages = gp_stage_count(ctx.game_data, gp);
        return Some(OutlinerEntry {
            pin_id: pin.to_owned(),
            kind: "work".to_owned(),
            title,
            subtitle: Some(format!("Stage {}/{max_stages}", gp.stage)),
            tile,
            stage: Some(gp.stage as i32),
            stage_count: Some(max_stages),
            seasons_left: Some(gp.seasons_left.max(0) as i32),
            alive: None,
            attitude: None,
            urgent,
            portrait_path: None,
            eta_seasons: route_eta_seasons(ctx.anchors, place_id.as_deref(), tile),
            place_id,
            status_tag: Some(status_tag.to_owned()),
        });
    }
    if let Some(sid_s) = clean.strip_prefix("works:")
        && let Ok(sid) = sid_s.parse::<SectId>()
        && let Some(sect) = ctx.db.sects.get(sid)
    {
        let tile = lookup_place_tile(sect.hq_place_id.as_deref(), ctx.place_tiles);
        let place_id = tile.and_then(|_| sect.hq_place_id.clone());
        let saved = sect
            .works_saving
            .as_ref()
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let due = sect
            .works_due
            .as_ref()
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        return Some(OutlinerEntry {
            pin_id: pin.to_owned(),
            kind: "work".to_owned(),
            title: format!("{} · Works Fund", sect.name),
            subtitle: Some(format!("{saved:.0} / {due:.0} LT")),
            tile,
            stage: None,
            stage_count: None,
            seasons_left: None,
            alive: None,
            attitude: None,
            urgent: false,
            portrait_path: None,
            eta_seasons: route_eta_seasons(ctx.anchors, place_id.as_deref(), tile),
            place_id,
            status_tag: Some("saving".to_owned()),
        });
    }
    let parts: Vec<&str> = clean.split([':', '|']).collect();
    if let Some((prov_s, kind, target_idx)) = match parts.as_slice() {
        [p, k] => Some((*p, *k, None)),
        [p, k, idx] => idx.parse::<usize>().ok().map(|i| (*p, *k, Some(i))),
        _ => None,
    } && let Some(vid) = parse_prefixed_id::<ProvinceId>("v", prov_s)
        && let Some(prov) = ctx.db.provinces.get(vid)
        && let Some((level, ruined, state, seasons_left)) =
            find_province_building(prov, kind, target_idx)
    {
        let tile = lookup_place_tile(prov.seat_place.as_deref(), ctx.place_tiles);
        let place_id = tile.and_then(|_| prov.seat_place.clone());
        let status = if ruined {
            "damaged"
        } else if state.as_deref() == Some("building") {
            "building"
        } else {
            "active"
        };
        return Some(OutlinerEntry {
            pin_id: pin.to_owned(),
            kind: "work".to_owned(),
            title: format!("{} · {}", prov.name, kind.replace('_', " ")),
            subtitle: Some(format!("Lv.{level}")),
            tile,
            stage: Some(level),
            stage_count: None,
            seasons_left,
            alive: None,
            attitude: None,
            urgent: ruined,
            portrait_path: None,
            eta_seasons: route_eta_seasons(ctx.anchors, place_id.as_deref(), tile),
            place_id,
            status_tag: Some(status.to_owned()),
        });
    }
    resolve_abode_work_pin(pin, clean, ctx)
}

fn resolve_abode_work_pin(pin: &str, clean: &str, ctx: &OutlinerCtx<'_>) -> Option<OutlinerEntry> {
    let pid = ctx.session.player_id.parse::<PersonId>().ok()?;
    let player = ctx.db.people.get(pid)?;
    let pid_s = pid.to_string();
    let home_place_id = ctx.anchors.abode_place_id.as_deref().or_else(|| {
        player
            .home_id
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty() && !is_fogged_place(Some(*s), ctx.db, ctx.place_tiles))
    });
    let home_qi = home_place_id
        .and_then(|h| parse_prefixed_id::<sim_core::PlaceId>("l", h))
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref());
    let l1_slot = home_qi.and_then(|q| q.get("layer1")?.get(&pid_s));
    let l1_entry = l1_slot
        .and_then(|s| {
            s.get("works")
                .and_then(|w| w.get(clean))
                .or_else(|| s.get(clean))
        })
        .filter(|e| e.get("left").and_then(Value::as_bool) != Some(true));
    let form_entry = player
        .formations
        .as_ref()
        .and_then(|f| f.get(clean))
        .or_else(|| home_qi.and_then(|q| q.get("abode")?.get("formations")?.get(clean)))
        .or_else(|| l1_slot.and_then(|s| s.get("formations")?.get(clean)));
    let l1_lv = l1_entry
        .and_then(|e| e.as_i64().or_else(|| e.get("level")?.as_i64()))
        .filter(|&v| v > 0)
        .map(|v| v as i32);
    let form_lv = form_entry
        .and_then(|e| e.as_i64().or_else(|| e.get("level")?.as_i64()).or(Some(1)))
        .filter(|&v| v > 0)
        .map(|v| v as i32);
    let extra_lv = player
        .extras
        .get("abode_work_levels")
        .and_then(|m| m.get(clean))
        .and_then(Value::as_i64)
        .filter(|&v| v > 0)
        .map(|v| v as i32);
    let in_list = player
        .extras
        .get("abode_works")
        .and_then(Value::as_array)
        .is_some_and(|a| a.iter().any(|v| v.as_str() == Some(clean)));
    let cur_lv = l1_lv.or(form_lv).or(extra_lv).or(in_list.then_some(1))?;

    let dormant = l1_entry.and_then(|e| e.get("dormant")?.as_bool()) == Some(true)
        || form_entry.and_then(|e| e.get("dormant")?.as_bool()) == Some(true)
        || sim_world::provinces::is_layer1_work_dormant(
            home_qi,
            &pid_s,
            player.extras.get("dormant_works"),
            clean,
        );
    let unpaid = l1_entry
        .or(form_entry)
        .and_then(|e| e.get("unpaid")?.as_i64())
        .unwrap_or(0);
    let fade_seasons = ctx
        .game_data
        .and_then(|gd| gd.map_works.works.get(clean)?.get("fade_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .max(1);
    let urgent = !dormant && unpaid > 0;
    let status = if dormant {
        "dormant"
    } else if unpaid > 0 {
        "unpaid"
    } else {
        "active"
    };
    let seasons_left = (unpaid > 0 && !dormant).then(|| (fade_seasons - unpaid).max(0) as i32);
    let title = ctx
        .game_data
        .and_then(|gd| {
            gd.map_works
                .works
                .get(clean)
                .and_then(|w| w.get("name").and_then(DataVal::as_str))
                .or_else(|| {
                    gd.crafting_formations
                        .formations
                        .get_by_key(clean)
                        .map(|f| f.name.as_str())
                })
        })
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| clean.replace('_', " "));
    let place_id = ctx.anchors.abode_place_id.clone();
    let tile = ctx.anchors.abode_tile;
    let eta_seasons = if tile.is_some() || place_id.is_some() {
        route_eta_seasons(ctx.anchors, place_id.as_deref(), tile)
    } else {
        None
    };
    Some(OutlinerEntry {
        pin_id: pin.to_owned(),
        kind: "work".to_owned(),
        title,
        subtitle: Some(format!("Lv.{cur_lv}")),
        tile,
        stage: Some(cur_lv),
        stage_count: None,
        seasons_left,
        alive: None,
        attitude: None,
        urgent,
        portrait_path: None,
        eta_seasons,
        place_id,
        status_tag: Some(status.to_owned()),
    })
}

fn find_province_building(
    prov: &sim_data::ProvinceRecord,
    target_kind: &str,
    target_idx: Option<usize>,
) -> Option<(i32, bool, Option<String>, Option<i32>)> {
    let parse_one = |key_hint: Option<&str>, v: &Value| {
        let kind = v
            .get("kind")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                key_hint
                    .map(|k| k.split('#').next().unwrap_or(k).trim())
                    .filter(|s| !s.is_empty())
            })?;
        if kind != target_kind {
            return None;
        }
        let state = v.get("state").and_then(Value::as_str).map(str::to_owned);
        let ruined = v.get("ruined").and_then(Value::as_bool).unwrap_or(false)
            || matches!(state.as_deref(), Some("ruined" | "cancelled"));
        let lv = v
            .as_i64()
            .or_else(|| v.get("level").and_then(Value::as_i64))
            .unwrap_or(i64::from(state.as_deref() != Some("building")));
        let left = v
            .get("left")
            .or_else(|| v.get("seasons_left"))
            .and_then(Value::as_i64)
            .map(|n| n.max(0) as i32);
        Some((if ruined { 0 } else { lv as i32 }, ruined, state, left))
    };
    let matches: Vec<_> = match prov.buildings.as_ref() {
        Some(Value::Object(obj)) => obj
            .iter()
            .filter_map(|(k, v)| parse_one(Some(k.as_str()), v))
            .collect(),
        Some(Value::Array(arr)) => arr.iter().filter_map(|v| parse_one(None, v)).collect(),
        _ => Vec::new(),
    };
    match target_idx {
        Some(idx) => matches.into_iter().nth(idx),
        None => matches.into_iter().next(),
    }
}
