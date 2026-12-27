//! Post-tick economy hooks (`mk_world_shares`, `sync_sect_price_indices`,
//! `shortage_streaks`/`chronic_shortage`, and `thien_xu_heat` decay).
//!
//! Extracted from `world_economy_craft_inputs.rs` to keep every production module
//! comfortably below the 780 LOC cap.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, RegionId, SectId, gmath};
use sim_data::MarketRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use crate::bilingual::{BilingualEvent, log_bilingual};

use super::EconomyConfig;
use super::world_economy::kind_of_class;

/// Runs post-tick economy hooks matching `world_economy.gd:1361-1369`:
/// `mk_world_shares`, `_quantize_market_prices`, `sync_sect_price_indices`,
/// `track_chronic_shortages`, and `thien_xu_heat` decay.
pub(super) fn run_post_tick_hooks(db: &mut WorldDb, cfg: &EconomyConfig, market_keys: &[String]) {
    sync_world_shares(db, market_keys);
    quantize_market_prices(db, market_keys, cfg.local.loc_band);
    sync_sect_price_indices(db);
    track_chronic_shortages(db, cfg, market_keys);
    decay_thien_xu_heat(db, cfg);
}

fn quantize_p4(v: f64) -> f64 {
    gmath::round(v * 10_000.0) / 10_000.0
}

fn quantize_p_loc_map(prices: &mut Map<String, Value>, class_p: &OrdMap<String, f64>, band: f64) {
    for (pk, pv) in prices.iter_mut() {
        let Some(raw) = pv.as_f64() else {
            continue;
        };
        let mut qv = quantize_p4(raw);
        if band >= 0.0
            && let Some(&p_q) = class_p.get(pk)
        {
            let lo_q = gmath::ceil(p_q * (1.0 - band) * 10_000.0 - 1e-9) / 10_000.0;
            let hi_q = gmath::floor(p_q * (1.0 + band) * 10_000.0 + 1e-9) / 10_000.0;
            qv = if lo_q > hi_q {
                p_q
            } else {
                gmath::clamp_f64(qv, lo_q, hi_q)
            };
        }
        *pv = json!(qv);
    }
}

/// Quantizes persisted `classes[cid].p`, `crafted[cid].p`, `regions[rid].p_loc`, and
/// `db.regions[rid].price_index` to 4 decimal places with inward band clamping
/// (`world_economy.gd:355-409`, `RC16-3A-P3-03`).
fn quantize_market_prices(db: &mut WorldDb, market_keys: &[String], loc_band: f64) {
    let band = loc_band.clamp(0.0, 0.99);
    for mk in market_keys {
        let mut class_p: OrdMap<String, f64> = OrdMap::new();
        let mut reg_ids: Vec<String> = Vec::new();
        if let Some(m) = db.markets.get_mut(mk) {
            if let Some(classes) = m.fields.get_mut("classes").and_then(Value::as_object_mut) {
                for (cid, cv) in classes.iter_mut() {
                    if let Some(obj) = cv.as_object_mut()
                        && let Some(p) = obj.get("p").and_then(Value::as_f64)
                    {
                        let qp = quantize_p4(p);
                        obj.insert("p".to_owned(), json!(qp));
                        class_p.insert(cid.clone(), qp);
                    }
                }
            }
            if let Some(crafted) = m.fields.get_mut("crafted").and_then(Value::as_object_mut) {
                for cv in crafted.values_mut() {
                    if let Some(obj) = cv.as_object_mut()
                        && let Some(p) = obj.get("p").and_then(Value::as_f64)
                    {
                        obj.insert("p".to_owned(), json!(quantize_p4(p)));
                    }
                }
            }
            if let Some(regs) = m.fields.get_mut("regions").and_then(Value::as_object_mut) {
                for (rid, rv) in regs.iter_mut() {
                    reg_ids.push(rid.clone());
                    if let Some(p_loc) = rv
                        .as_object_mut()
                        .and_then(|o| o.get_mut("p_loc"))
                        .and_then(Value::as_object_mut)
                    {
                        quantize_p_loc_map(p_loc, &class_p, band);
                    }
                }
            }
        }
        for rid_s in reg_ids {
            if let Some(rid) = parse_prefixed_id::<RegionId>("r", &rid_s)
                && let Some(reg) = db.regions.get_mut(rid)
                && let Some(pi) = reg.price_index.as_mut().and_then(Value::as_object_mut)
            {
                quantize_p_loc_map(pi, &class_p, band);
            }
        }
    }
}

fn sync_world_shares(db: &mut WorldDb, market_keys: &[String]) {
    let mut tot: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    for mk in market_keys {
        let Some(classes) = db
            .markets
            .get(mk)
            .and_then(|m| m.fields.get("classes"))
            .and_then(Value::as_object)
        else {
            continue;
        };
        for (cid, cv) in classes {
            let Some(pool) = cv.get("pool").and_then(Value::as_object) else {
                continue;
            };
            if !tot.contains_key(cid) {
                tot.insert(cid.clone(), OrdMap::new());
            }
            let Some(entry) = tot.get_mut(cid) else {
                continue;
            };
            for (g, v) in pool {
                if let Some(val) = v.as_f64()
                    && val > 0.0
                {
                    let prev = entry.get(g).copied().unwrap_or(0.0);
                    entry.insert(g.clone(), prev + val);
                }
            }
        }
    }
    let mut fields = OrdMap::new();
    fields.insert("id".to_owned(), Value::String("mk_world_shares".to_owned()));
    for (cid, goods_map) in tot.iter() {
        let mut keys: Vec<String> = goods_map.keys().cloned().collect();
        keys.sort();
        let sum: f64 = keys.iter().filter_map(|k| goods_map.get(k)).sum();
        let mut sh = Map::new();
        if sum > 0.0 {
            let inv = 1.0 / sum;
            for g in keys {
                if let Some(&v) = goods_map.get(&g)
                    && v * inv > 0.0
                {
                    sh.insert(g, json!(v * inv));
                }
            }
        }
        fields.insert(cid.clone(), Value::Object(sh));
    }
    db.markets.insert(
        "mk_world_shares".to_owned(),
        MarketRecord {
            id: "mk_world_shares".to_owned(),
            fields,
        },
    );
}

fn sync_sect_price_indices(db: &mut WorldDb) {
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        let Some(rid_s) = db.sects.get(sid).and_then(|s| {
            if s.status.as_deref() != Some("active") {
                return None;
            }
            let hq_reg = s
                .hq_place_id
                .as_deref()
                .and_then(|p| parse_prefixed_id::<PlaceId>("l", p))
                .and_then(|pl_id| db.places.get(pl_id))
                .and_then(|pl| pl.region_id.clone());
            hq_reg.or_else(|| s.regions.first().cloned())
        }) else {
            continue;
        };
        let Some(pi) = parse_prefixed_id::<RegionId>("r", &rid_s)
            .and_then(|rid| db.regions.get(rid))
            .and_then(|r| r.price_index.clone())
            .filter(|v| v.as_object().is_some_and(|o| !o.is_empty()))
        else {
            continue;
        };
        if let Some(s) = db.sects.get_mut(sid) {
            s.extras.insert("local_price_index".to_owned(), pi);
        }
    }
}

fn track_chronic_shortages(db: &mut WorldDb, cfg: &EconomyConfig, market_keys: &[String]) {
    let clock_ys = db.world.w_clock.as_ref().map(|c| {
        (
            c.get("year").and_then(Value::as_i64),
            c.get("season_i").and_then(Value::as_i64),
        )
    });
    let streak_min = cfg.price.shortage_streak_seasons.max(1);
    let cooldown_s = cfg.price.shortage_event_cooldown_seasons.max(1);

    let mut events: Vec<BilingualEvent> = Vec::new();
    for mkey in market_keys {
        let Some((m_season, place_id, sid, mut streaks, mut logged, entries)) =
            db.markets.get(mkey).map(|m| {
                let ms = m.fields.get("season").and_then(Value::as_i64).unwrap_or(0);
                let pid = m
                    .fields
                    .get("primary_market_place_id")
                    .or_else(|| m.fields.get("hub_place_id"))
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let s = m
                    .fields
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let st = m
                    .fields
                    .get("shortage_streaks")
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                let lg = m
                    .fields
                    .get("shortage_logged_season")
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                let mut rows: Vec<(String, String, f64, f64)> = Vec::new();
                for bucket_k in ["classes", "crafted"] {
                    if let Some(b) = m.fields.get(bucket_k).and_then(Value::as_object) {
                        for (cid, cv) in b {
                            let kind = cv
                                .get("kind")
                                .and_then(Value::as_str)
                                .unwrap_or_else(|| kind_of_class(cid))
                                .to_owned();
                            let p = cv.get("p").and_then(Value::as_f64).unwrap_or(1.0);
                            let d = cv.get("d").and_then(Value::as_f64).unwrap_or(0.0);
                            rows.push((cid.clone(), kind, p, d));
                        }
                    }
                }
                (ms, pid, s, st, lg, rows)
            })
        else {
            continue;
        };
        let (w_year, w_season) = match clock_ys {
            Some((Some(y), Some(si))) => (y, si),
            Some((Some(y), None)) => (y, gmath::posmod(m_season, 4)),
            _ => (m_season.div_euclid(4), gmath::posmod(m_season, 4)),
        };
        let place_name = parse_prefixed_id::<PlaceId>("l", &place_id)
            .and_then(|pl_id| db.places.get(pl_id))
            .map(|pl| pl.name.as_str())
            .filter(|n| !n.is_empty())
            .unwrap_or(mkey.as_str())
            .to_owned();

        let mut active_shortages: Vec<Value> = Vec::new();
        for (cid, kind, p_val, d_val) in entries {
            let p_max = cfg.classes.p_max.get(&kind).copied().unwrap_or(1.8);
            if d_val > 1e-6 && p_val >= p_max * 0.98 - 1e-6 {
                let st_n = streaks.get(&cid).and_then(Value::as_i64).unwrap_or(0) + 1;
                streaks.insert(cid.clone(), json!(st_n));
                if st_n >= streak_min {
                    active_shortages.push(Value::String(cid.clone()));
                    let last_s = logged.get(&cid).and_then(Value::as_i64).unwrap_or(-999_999);
                    if m_season - last_s >= cooldown_s {
                        logged.insert(cid.clone(), json!(m_season));
                        let mut data = Map::new();
                        data.insert("market_id".to_owned(), json!(mkey));
                        data.insert("sect_id".to_owned(), json!(sid));
                        data.insert("place_id".to_owned(), json!(place_id));
                        data.insert("place_name".to_owned(), json!(place_name));
                        data.insert("class_id".to_owned(), json!(cid));
                        data.insert("class_key".to_owned(), json!(cid));
                        data.insert("kind".to_owned(), json!(kind));
                        data.insert("price".to_owned(), json!(p_val));
                        data.insert("streak".to_owned(), json!(st_n));
                        data.insert("text_key".to_owned(), json!("history.chronic_shortage"));
                        data.insert(
                            "text_params".to_owned(),
                            json!({
                                "place": place_name,
                                "class_key": cid,
                                "price": p_val,
                                "streak": st_n,
                            }),
                        );
                        events.push(BilingualEvent {
                            year: w_year,
                            season: w_season,
                            event_type: "shortage".to_owned(),
                            en: format!(
                                "Chronic {cid} shortage grips {place_name} ({p_val:.2}x price for {st_n} seasons)."
                            ),
                            vi: format!(
                                "Tình trạng khan hiếm {cid} kéo dài tại {place_name} (giá {p_val:.2}x trong {st_n} mùa)."
                            ),
                            places: if place_id.is_empty() {
                                Vec::new()
                            } else {
                                vec![place_id.clone()]
                            },
                            data,
                            news: true,
                            ..BilingualEvent::default()
                        });
                    }
                }
            } else {
                streaks.insert(cid, json!(0));
            }
        }
        if let Some(m) = db.markets.get_mut(mkey) {
            m.fields
                .insert("shortage_streaks".to_owned(), Value::Object(streaks));
            m.fields
                .insert("shortage_logged_season".to_owned(), Value::Object(logged));
            m.fields.insert(
                "active_shortages".to_owned(),
                Value::Array(active_shortages),
            );
        }
    }
    for ev in events {
        let _ = log_bilingual(db, ev);
    }
}

fn decay_thien_xu_heat(db: &mut WorldDb, cfg: &EconomyConfig) {
    let cur_year = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if cur_year <= 0 {
        return;
    }
    let decay_per_year = cfg.black_markets.thien_xu_heat_decay_per_year.max(1);
    let living: Vec<PersonId> = db.living().to_vec();
    for pid in living {
        let Some(p) = db.people.get_mut(pid) else {
            continue;
        };
        if let Some(cur_heat) = p.extras.get("thien_xu_heat").and_then(Value::as_i64)
            && cur_heat > 0
        {
            match p
                .extras
                .get("thien_xu_heat_last_decay_year")
                .and_then(Value::as_i64)
            {
                None => {
                    p.extras
                        .insert("thien_xu_heat_last_decay_year".to_owned(), json!(cur_year));
                }
                Some(last_y) if cur_year > last_y => {
                    let elapsed = cur_year - last_y;
                    let next = (cur_heat - elapsed * decay_per_year).max(0);
                    p.extras.insert("thien_xu_heat".to_owned(), json!(next));
                    p.extras
                        .insert("thien_xu_heat_last_decay_year".to_owned(), json!(cur_year));
                }
                _ => {}
            }
        }
    }
}
