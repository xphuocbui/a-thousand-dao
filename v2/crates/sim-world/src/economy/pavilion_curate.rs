//! Yearly Showcase curation, shared template-backed item generator (used by both Showcase and
//! House Auction lots), and F16 manual leak arming/discovery.

use std::collections::BTreeSet;

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, fnv1a_64_str, gmath};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::bilingual::{BilingualEvent, log_bilingual};

use super::outbound::is_destroyed;
use super::pavilion::{
    SHOWCASE_PREFIX, VAULT_PREFIX, effective_showcase_kind, max_showcase_slots, showcase_owner,
    vault_owner,
};
pub(crate) use super::pavilion_curate_gen::{
    CuratedItemReq, category_has_candidates, generate_curated_item, weighted_pick_key,
};
use super::{economy_config, sect_econ_extra, v_appraised};

/// Parameters describing an F16 outside-territory forbidden manual leak event.
#[derive(Debug, Clone, Copy)]
pub struct ManualLeakSpec<'a> {
    pub sect_owner_id: &'a str,
    pub seller_id: &'a str,
    pub buyer_id: &'a str,
    pub place_id: &'a str,
    pub item_id: &'a str,
    pub item_name: &'a str,
    pub year: i32,
    pub season: u32,
    pub channel: &'a str,
}

fn pick_slot_count(pkind: &str, max_slots: usize, rng: &mut GodotPcg32) -> usize {
    if let Some(sc) = economy_config().showcase.slots.get(&pkind.to_owned())
        && !sc.counts.is_empty()
        && sc.counts.len() == sc.weights.len()
    {
        let total: u32 = sc.weights.iter().sum();
        if total > 0 {
            let mut roll = rng.next_u32() % total;
            for (&cnt, &w) in sc.counts.iter().zip(sc.weights.iter()) {
                if roll < w {
                    return cnt.min(max_slots);
                }
                roll -= w;
            }
        }
    }
    if pkind == "great_seat" || pkind == "market" {
        1 + (rng.next_u32() as usize % max_slots.max(1))
    } else {
        rng.next_u32() as usize % (max_slots + 1)
    }
}

/// Keyed, idempotent yearly Showcase expiration & pedestal replenishment pass.
pub fn curate_showcase_yearly(db: &mut WorldDb, year: i32, game_seed: &str) -> usize {
    let cfg = economy_config();
    let hold_years = cfg.appraisal.showcase_hold_years.max(1);
    let cur_y = i64::from(year);
    let mut expired = Vec::new();
    let mut old_auto = Vec::new();
    for (id, it) in db.items.iter() {
        let Some(owner) = it.owner_id.as_deref() else {
            continue;
        };
        let is_sc = owner.starts_with(SHOWCASE_PREFIX);
        let is_vt = owner.starts_with(VAULT_PREFIX);
        if (!is_sc && !is_vt) || is_destroyed(it) {
            continue;
        }
        if is_sc && it.extras.get("pavilion_source").and_then(Value::as_str) == Some("auto") {
            let sy = it
                .extras
                .get("showcase_year")
                .and_then(Value::as_i64)
                .unwrap_or(-1);
            if sy != cur_y {
                old_auto.push(id);
            }
            continue;
        }
        let placed = it
            .extras
            .get("pawned_year")
            .or_else(|| it.extras.get("showcase_year"))
            .and_then(Value::as_i64)
            .unwrap_or(cur_y);
        if cur_y - placed >= hold_years {
            expired.push(id);
        }
    }
    let count = expired.len();
    for id in expired {
        if let Some(it) = db.items.get_mut(id) {
            it.extras.insert("destroyed_year".to_owned(), json!(cur_y));
        }
        let _ = db.set_item_owner(id, None);
    }
    for id in old_auto {
        let _ = db.remove_item(id);
    }

    let default_weights: [(&str, u32); 7] = [
        ("artifact", 40),
        ("artifact_blueprint", 15),
        ("diagram_manual", 12),
        ("talisman_pattern", 10),
        ("storage", 10),
        ("beast_egg", 7),
        ("insect_brood", 6),
    ];
    let cat_weights: Vec<(&str, u32)> = if cfg.showcase.category_weights.is_empty() {
        default_weights.to_vec()
    } else {
        cfg.showcase
            .category_weights
            .iter()
            .map(|(k, &w)| (k.as_str(), w))
            .collect()
    };

    let venues: Vec<(PlaceId, String, String)> = db
        .places
        .iter()
        .filter_map(|(pl_id, p)| {
            if p.market == Some(false) {
                return None;
            }
            let eff_kind = effective_showcase_kind(p)?;
            if p.kind.as_deref() != Some("market") && p.market != Some(true) {
                return None;
            }
            let done_y = p
                .showcase_year
                .or_else(|| p.extras.get("showcase_year").and_then(Value::as_i64));
            (done_y != Some(cur_y)).then(|| (pl_id, p.id.clone(), eff_kind.to_owned()))
        })
        .collect();
    for (pl_id, pid_s, pkind) in venues {
        let max_slots = max_showcase_slots(&pkind);
        let sc_owner = showcase_owner(&pid_s);
        let mut have = db
            .items_by_owner(&sc_owner)
            .iter()
            .filter(|&&iid| db.items.get(iid).is_some_and(|it| !is_destroyed(it)))
            .count();
        let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "showcase:{game_seed}:{pid_s}:{year}"
        )));
        let want = pick_slot_count(&pkind, max_slots, &mut rng);
        if have < want {
            let v_owner = vault_owner(&pid_s);
            let mut fifo: Vec<(i64, ItemId)> = db
                .items_by_owner(&v_owner)
                .iter()
                .filter_map(|&iid| {
                    let it = db.items.get(iid)?;
                    if is_destroyed(it) {
                        return None;
                    }
                    let seq = it
                        .extras
                        .get("vault_seq")
                        .and_then(Value::as_i64)
                        .unwrap_or(i64::MAX);
                    Some((seq, iid))
                })
                .collect();
            fifo.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp_lex(b.1)));
            for (_, vid) in fifo {
                if have >= want {
                    break;
                }
                if let Some(it) = db.items.get_mut(vid) {
                    it.extras.insert("showcase_year".to_owned(), json!(cur_y));
                }
                let _ = db.set_item_owner(vid, Some(sc_owner.clone()));
                have += 1;
            }
        }
        let to_add = want.saturating_sub(have);
        let is_gs = pkind == "great_seat";
        // Pre-filter empty candidate categories before sampling (`RC6-03-P2-16`).
        let avail_weights: Vec<(&str, u32)> = cat_weights
            .iter()
            .copied()
            .filter(|&(c, w)| w > 0 && category_has_candidates(c, is_gs, true))
            .collect();
        let active_weights = if avail_weights.is_empty() {
            &cat_weights
        } else {
            &avail_weights
        };
        for seq in 0..to_add {
            let category = weighted_pick_key(active_weights, &mut rng);
            let tags = [
                ("showcase_year", json!(cur_y)),
                ("pavilion_source", Value::String("auto".to_owned())),
            ];
            let _ = generate_curated_item(
                db,
                &CuratedItemReq {
                    category,
                    is_great_seat: is_gs,
                    owner_key: &sc_owner,
                    extra_tags: &tags,
                    seq,
                    for_showcase: true,
                },
                &mut rng,
            );
        }
        if let Some(place) = db.places.get_mut(pl_id) {
            place.showcase_year = Some(cur_y);
        }
    }
    count
}

fn place_tile_f64(db: &WorldDb, place_id: &str) -> Option<(f64, f64)> {
    let arr = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.tile.as_ref())
        .and_then(Value::as_array)?;
    Some((arr.first()?.as_f64()?, arr.get(1)?.as_f64()?))
}

/// Arms an F16 outside-territory forbidden manual leak record inside `db.world.extras["w_manual_leaks"]`
/// using the canonical oracle schema (`owner_sect_id`/`seller_id`/`holder_id`/`seasons_remaining`,
/// `dist = d_reach` fallback when tile missing, `RC6-03-P1-08`).
pub fn arm_manual_leak(db: &mut WorldDb, spec: &ManualLeakSpec<'_>) {
    let mcfg = &economy_config().manual_leak;
    let trail = mcfg.trail_seasons.max(1);
    let d_reach = mcfg.d_reach.max(1.0);
    let dist = spec
        .sect_owner_id
        .parse::<sim_core::SectId>()
        .ok()
        .and_then(|sid| db.sects.get(sid))
        .and_then(|s| s.hq_place_id.as_deref())
        .and_then(|hp| place_tile_f64(db, hp))
        .zip(place_tile_f64(db, spec.place_id))
        .map_or(d_reach, |((x1, y1), (x2, y2))| {
            let dx = x1 - x2;
            let dy = y1 - y2;
            gmath::sqrt(dx * dx + dy * dy)
        });
    let key = "w_manual_leaks".to_owned();
    if db.world.extras.get(&key).is_none() {
        db.world.extras.insert(key.clone(), OrdMap::new());
    }
    let Some(rec) = db.world.extras.get_mut(&key) else {
        return;
    };
    rec.insert("id".to_owned(), Value::String(key));
    let seq = rec
        .get("next_seq")
        .or_else(|| rec.get("next_leak_id"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0)
        + 1;
    rec.insert("next_seq".to_owned(), json!(seq));
    let lid = format!("leak_{seq}");
    let entry = json!({
        "id": lid,
        "owner_sect_id": spec.sect_owner_id,
        "seller_id": spec.seller_id,
        "holder_id": spec.buyer_id,
        "place_id": spec.place_id,
        "item_id": spec.item_id,
        "item_name": spec.item_name,
        "channel": spec.channel,
        "dist": dist,
        "seasons_remaining": trail,
        "armed_year": i64::from(spec.year),
        "armed_season": i64::from(spec.season),
        "discovered": false,
    });
    match rec.get_mut("leaks") {
        Some(Value::Array(arr)) => arr.push(entry),
        _ => {
            rec.insert("leaks".to_owned(), Value::Array(vec![entry]));
        }
    }
}

/// Rolls F16 discovery checks for active manual leaks (`RC6-03-P1-08`):
/// - Reads canonical oracle schema (`id`, `owner_sect_id`, `seller_id`, `holder_id`,
///   `seasons_remaining`) AND legacy v2 alias keys (`leak_id`, `sect_owner_id`, `buyer_id`,
///   `expires_season`) on read.
/// - Rolls exact `trail_seasons` (`20`) times by decrementing `seasons_remaining` once per roll.
/// - Defaults missing-tile `dist` to `cfg.d_reach`.
/// - Prunes both discovered and expired (`seasons_remaining <= 0`) leaks from `w_manual_leaks`.
pub fn tick_manual_leaks(db: &mut WorldDb, abs_season: i64, game_seed: &str) -> usize {
    let cfg = &economy_config().manual_leak;
    let d_reach = cfg.d_reach.max(1.0);
    let penalty = sect_econ_extra().leak_discovered_penalty;
    let raw_leaks: Vec<Value> = db
        .world
        .extras
        .get("w_manual_leaks")
        .and_then(|r| r.get("leaks"))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if raw_leaks.is_empty() {
        return 0;
    }
    let mut kept = Vec::with_capacity(raw_leaks.len());
    let mut penalties: Vec<(sim_core::SectId, PersonId)> = Vec::new();
    let mut events: Vec<BilingualEvent> = Vec::new();
    let year = abs_season.div_euclid(4);
    let season = gmath::posmod(abs_season, 4);
    let mut discovered = 0usize;
    for mut entry in raw_leaks {
        let already = entry
            .get("discovered")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if already {
            // Prune previously discovered leaks (`RC6-03-P1-08`).
            continue;
        }
        let rem_before = if let Some(sr) = entry.get("seasons_remaining").and_then(Value::as_i64) {
            sr
        } else if let Some(exp) = entry.get("expires_season").and_then(Value::as_i64) {
            // Legacy v2 schema conversion: exact remaining rolls without off-by-one 21st roll.
            exp - abs_season
        } else {
            0
        };
        if rem_before <= 0 {
            continue;
        }
        let rem_after = rem_before - 1;
        if let Some(obj) = entry.as_object_mut() {
            obj.insert("seasons_remaining".to_owned(), json!(rem_after));
        }

        let leak_id_s = entry
            .get("id")
            .and_then(Value::as_str)
            .map(str::to_owned)
            .or_else(|| {
                entry
                    .get("leak_id")
                    .and_then(Value::as_i64)
                    .map(|n| format!("leak_{n}"))
            })
            .unwrap_or_else(|| "leak_0".to_owned());
        let item_id = entry
            .get("item_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let item_name = entry
            .get("item_name")
            .and_then(Value::as_str)
            .unwrap_or(&item_id)
            .to_owned();
        let sect_s = entry
            .get("owner_sect_id")
            .or_else(|| entry.get("sect_owner_id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let place_s = entry
            .get("place_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let seller_s = entry
            .get("seller_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let holder_s = entry
            .get("holder_id")
            .or_else(|| entry.get("buyer_id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let Some((sect_name, mil_lv, hq_tile)) = sect_s
            .parse::<sim_core::SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .filter(|s| s.status.as_deref() == Some("active"))
            .map(|s| {
                let m = s
                    .levels
                    .as_ref()
                    .and_then(|l| l.get("military"))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let tile = s
                    .hq_place_id
                    .as_deref()
                    .and_then(|hp| place_tile_f64(db, hp));
                (s.name.clone(), m, tile)
            })
        else {
            if rem_after > 0 {
                kept.push(entry);
            }
            continue;
        };
        let dist = entry
            .get("dist")
            .and_then(Value::as_f64)
            .or_else(|| {
                let (x1, y1) = hq_tile?;
                let (x2, y2) = place_tile_f64(db, &place_s)?;
                let dx = x1 - x2;
                let dy = y1 - y2;
                Some(gmath::sqrt(dx * dx + dy * dy))
            })
            .unwrap_or(d_reach);
        let dist_factor = (1.0 - dist.max(0.0) / d_reach).max(cfg.min_dist_factor);
        let p = (cfg.p0 * (1.0 + cfg.military_step * mil_lv) * dist_factor).clamp(0.0, 1.0);
        let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "leak:{game_seed}:{leak_id_s}:{item_id}:{abs_season}"
        )));
        if p > 0.0 && (rng.randf() as f64) < p {
            let mut people = Vec::new();
            if let Ok(sid) = sect_s.parse::<sim_core::SectId>() {
                if let Ok(pid) = seller_s.parse::<PersonId>() {
                    penalties.push((sid, pid));
                    people.push(seller_s.clone());
                }
                if !holder_s.is_empty()
                    && holder_s != seller_s
                    && let Ok(bid) = holder_s.parse::<PersonId>()
                {
                    penalties.push((sid, bid));
                    people.push(holder_s.clone());
                }
            }
            let pen_i = gmath::floori(penalty);
            let mut data = Map::new();
            data.insert("sect".to_owned(), json!(sect_s));
            data.insert("seller".to_owned(), json!(seller_s));
            data.insert("holder".to_owned(), json!(holder_s));
            data.insert("item".to_owned(), json!(item_id));
            data.insert("leak_id".to_owned(), json!(leak_id_s));
            data.insert("penalty".to_owned(), json!(pen_i));
            data.insert("text_key".to_owned(), json!("news.manual_leak_discovered"));
            events.push(BilingualEvent {
                year,
                season,
                event_type: "manual_leak_discovered".to_owned(),
                en: format!(
                    "{sect_name} discovered the leak of its forbidden manual {item_name} (standing {pen_i})."
                ),
                vi: format!(
                    "{sect_name} phát hiện bí tịch cấm {item_name} bị lộ ra ngoài (quan hệ {pen_i})."
                ),
                people,
                places: if place_s.is_empty() {
                    Vec::new()
                } else {
                    vec![place_s]
                },
                data,
                news: true,
            });
            discovered += 1;
            // Prune discovered leak immediately (`RC6-03-P1-08`).
            continue;
        }
        if rem_after > 0 {
            kept.push(entry);
        }
    }
    if let Some(rec) = db.world.extras.get_mut("w_manual_leaks") {
        rec.insert("leaks".to_owned(), Value::Array(kept));
    }
    for (sid, pid) in penalties {
        let _ = crate::sects::members::change_standing(db, sid, pid, penalty, 0.0);
    }
    for ev in events {
        let _ = log_bilingual(db, ev);
    }
    discovered
}

/// Annual deterministic Hắc Thị `shadow_lots` rotation at appraised pricing (`T-041`).
///
/// Idempotent per `year` via `w_world_ledgers["shadow_lots_year"]`, prunes stale auto-rotated
/// `owner_id == "black_market"` backing items, preserves any `"pinned": true` entries, and mints
/// fresh curated lots per active black-market hub priced at `ceil(v_appraised * hub.markup_mult)`.
pub fn rotate_black_market_shadow_lots(db: &mut WorldDb, year: i32, game_seed: &str) -> usize {
    let cur_y = i64::from(year);
    let already = db
        .world
        .w_world_ledgers
        .as_ref()
        .is_some_and(|l| l.get("shadow_lots_year").and_then(Value::as_i64) == Some(cur_y));
    if already {
        return 0;
    }

    let bm_cfg = &economy_config().black_markets;
    let default_markup = bm_cfg.default_markup_mult.max(1.0);
    let default_risk = bm_cfg.scandal_risk_base.clamp(0.0, 1.0);

    let mut hubs: Vec<(String, f64, f64)> = db
        .places
        .iter()
        .filter_map(|(_, pl)| {
            let id_num = pl.id.strip_prefix('l').and_then(|s| s.parse::<i64>().ok());
            let eff_pid = pl.continent_id.filter(|&c| c >= 0).or(id_num);
            let matched = bm_cfg.hubs.iter().find(|h| eff_pid == Some(h.place_id));
            let is_bm = matched.is_some()
                || pl.kind.as_deref() == Some("black_market")
                || pl.extras.get("black_market_hub").and_then(Value::as_bool) == Some(true);
            if !is_bm {
                return None;
            }
            let markup = matched
                .map_or(default_markup, |h| h.markup_mult)
                .clamp(1.0, 3.0);
            let risk = matched
                .map_or(default_risk, |h| h.scandal_risk)
                .clamp(0.0, 1.0);
            Some((pl.id.clone(), markup, risk))
        })
        .collect();
    hubs.sort_by(|a, b| a.0.cmp(&b.0));
    if hubs.is_empty() {
        return 0;
    }

    let mut next_lots: Vec<Value> = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter(|v| {
                    v.get("pinned").and_then(Value::as_bool) == Some(true)
                        && v.get("sold").and_then(Value::as_bool) != Some(true)
                })
                .cloned()
                .collect()
        })
        .unwrap_or_default();
    let pinned_item_ids: BTreeSet<u32> = next_lots
        .iter()
        .filter_map(|v| {
            v.get("item_id")
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<ItemId>().ok())
                .map(IdKey::get)
        })
        .collect();

    // Prune unpurchased, unpinned auto-rotated backing items from prior years (`owner_id == "black_market"`).
    let stale_items: Vec<ItemId> = db
        .items_by_owner("black_market")
        .iter()
        .copied()
        .filter(|&iid| {
            !pinned_item_ids.contains(&iid.get())
                && db.items.get(iid).is_some_and(|it| {
                    it.extras.get("shadow_rotation").and_then(Value::as_bool) == Some(true)
                        && it.extras.get("shadow_year").and_then(Value::as_i64) != Some(cur_y)
                })
        })
        .collect();
    for iid in stale_items {
        let _ = db.remove_item(iid);
    }

    let raw_weights: [(&str, u32); 6] = [
        ("artifact", 34),
        ("storage", 18),
        ("diagram_manual", 16),
        ("talisman_pattern", 12),
        ("treasure", 12),
        ("phu_bao", 8),
    ];
    let avail_weights: Vec<(&str, u32)> = raw_weights
        .iter()
        .copied()
        .filter(|&(c, w)| w > 0 && category_has_candidates(c, true, false))
        .collect();
    let active_weights = if avail_weights.is_empty() {
        &raw_weights[..]
    } else {
        &avail_weights[..]
    };

    let mut generated = 0_usize;
    for (place_id, markup_mult, scandal_risk) in hubs {
        let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "shadow_lots:{game_seed}:{place_id}:{year}"
        )));
        let want = 2 + (rng.next_u32() as usize % 2);
        for seq in 0..want {
            let category = weighted_pick_key(active_weights, &mut rng);
            let tags = [
                ("shadow_rotation", Value::Bool(true)),
                ("shadow_year", json!(cur_y)),
                ("shadow_place_id", Value::String(place_id.clone())),
            ];
            let Some(iid) = generate_curated_item(
                db,
                &CuratedItemReq {
                    category,
                    is_great_seat: true,
                    owner_key: "black_market",
                    extra_tags: &tags,
                    seq,
                    for_showcase: false,
                },
                &mut rng,
            ) else {
                continue;
            };
            let Some((name, kind, grade, tier, v_app)) = db.items.get(iid).map(|it| {
                let va = v_appraised(it).max(1);
                (
                    it.name.clone().unwrap_or_else(|| iid.to_string()),
                    it.kind.clone().unwrap_or_else(|| category.to_owned()),
                    it.grade.or(it.tier).unwrap_or(1).max(0),
                    it.tier.unwrap_or(1).max(0),
                    va,
                )
            }) else {
                continue;
            };
            let price_lt = gmath::ceili((v_app as f64) * markup_mult - 1e-6).max(v_app);
            next_lots.push(json!({
                "id": format!("slot_{year}_{place_id}_{}", seq + 1),
                "item_id": iid.to_string(),
                "place_id": place_id,
                "name": name,
                "kind": kind,
                "grade": grade,
                "tier": tier,
                "v_appraised": v_app,
                "price": price_lt,
                "heat_risk": scandal_risk,
                "year": cur_y,
                "sold": false,
            }));
            generated += 1;
        }
    }

    let ledgers = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    ledgers.insert("shadow_lots".to_owned(), Value::Array(next_lots));
    ledgers.insert("shadow_lots_year".to_owned(), json!(cur_y));
    generated
}
