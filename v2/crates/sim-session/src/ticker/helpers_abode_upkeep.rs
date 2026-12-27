//! `MapWorks.upkeep` all-or-nothing billing, Layer-1 Earth (`tho`) purity discount, and
//! `unpaid`/`fade_seasons` level decay (`RC17-5B-07`; mirrors `map_works.gd:329-375`).

use serde_json::{Value, json};
use sim_core::{PersonId, PlaceId, gmath};
use sim_data::{DataVal, GameData, PersonRecord, PlaceRecord};
use sim_rules::character::LinhCan;
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};
use sim_world::provinces::cave_abode::work_def;

fn holds_place(p: &PersonRecord, place: &PlaceRecord) -> bool {
    if place.owner_key.as_ref().and_then(Value::as_str) == Some(p.id.as_str()) {
        return true;
    }
    let holder = place
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or_else(|| place.sect_id.as_deref().filter(|s| !s.is_empty()));
    holder.is_some()
        && holder == p.sect_id.as_deref().filter(|s| !s.is_empty())
        && p.sect_rank.as_deref() == Some("tong_chu")
}

fn is_layer1_work_dormant(qi: &Value, person: &PersonRecord, work_id: &str) -> bool {
    let w_key = format!("w:{work_id}");
    let check = |v: Option<&Value>| {
        v.and_then(Value::as_array).is_some_and(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .any(|d| d == work_id || d == w_key)
        })
    };
    check(qi.get("abode").and_then(|a| a.get("dormant")))
        || check(person.extras.get("dormant_works"))
}

fn layer2_production_gain(gd: &GameData, qi: &Value) -> f64 {
    let Some(l2) = qi.get("layer2").and_then(Value::as_object) else {
        return 0.0;
    };
    let mut total = 0.0_f64;
    for (id, entry) in l2 {
        let base_id = id.split(':').next().unwrap_or(id.as_str());
        let Some(def) = work_def(gd, base_id) else {
            continue;
        };
        if def.get("stat").and_then(DataVal::as_str) != Some("production") {
            continue;
        }
        let per = def
            .get("per_level")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        let lv = entry.get("level").and_then(Value::as_f64).unwrap_or(0.0);
        if lv > 0.0 {
            total += per * lv;
        }
    }
    total
}

/// Steps seasonal upkeep for all upkept Layer-1 (home) and held Layer-2 works belonging to `player_id`.
///
/// Enforces all-or-nothing billing per work (no partial purse drain), applies the Layer-1 Earth
/// (`tho`) purity discount (`tho_upkeep_cut_per_purity`, capped at `0.9`), increments `unpaid` on
/// missed bills, decrements `level` (removing at `0`) at `fade_seasons`, and calls
/// `sync_person_home_works` when any Layer-1 work fades.
pub(super) fn step_player_abode_works_upkeep(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
) {
    let Some(data) = gd else {
        return;
    };
    let Some(person) = db.people.get(player_id).cloned() else {
        return;
    };
    let pid_str = player_id.to_string();
    let tho_cut_per = data
        .map_works
        .config
        .get("tho_upkeep_cut_per_purity")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.004);
    let tho = LinhCan::from_person(&person).purity("tho").max(0.0);
    let cut = (tho * tho_cut_per).clamp(0.0, 0.9);
    let holder = if db.ledger.player_id() == Some(player_id) {
        Holder::Player
    } else {
        Holder::Npc(player_id)
    };

    let mut place_ids: Vec<PlaceId> = db.places.iter().map(|(lid, _)| lid).collect();
    place_ids.sort_by(|a, b| a.cmp_numeric(*b));

    let mut home_works_changed = false;
    for lid in place_ids {
        let Some((has_l1, has_l2, site_base_output)) = db.places.get(lid).map(|pl| {
            let qi = pl.qi.as_ref();
            let l1 = qi
                .and_then(|q| q.get("layer1")?.get(&pid_str)?.as_object())
                .is_some_and(|m| !m.is_empty());
            let l2 = holds_place(&person, pl)
                && qi
                    .and_then(|q| q.get("layer2")?.as_object())
                    .is_some_and(|m| !m.is_empty());
            let base_out = pl
                .site
                .as_ref()
                .and_then(|s| s.get("base_output"))
                .and_then(Value::as_f64);
            (l1, l2, base_out)
        }) else {
            continue;
        };
        if !has_l1 && !has_l2 {
            continue;
        }
        let Some(mut qi_val) = db.places.get(lid).and_then(|pl| pl.qi.clone()) else {
            continue;
        };
        let mut qi_dirty = false;
        let mut site_prod_dirty = false;

        for layer in [1_u8, 2_u8] {
            if (layer == 1 && !has_l1) || (layer == 2 && !has_l2) {
                continue;
            }
            let work_keys: Vec<String> = {
                let map_opt = if layer == 1 {
                    qi_val
                        .get("layer1")
                        .and_then(|l1| l1.get(&pid_str))
                        .and_then(Value::as_object)
                } else {
                    qi_val.get("layer2").and_then(Value::as_object)
                };
                let mut keys: Vec<String> = map_opt
                    .map(|m| m.keys().cloned().collect())
                    .unwrap_or_default();
                keys.sort();
                keys
            };
            for wid in work_keys {
                let base_id = wid.split(':').next().unwrap_or(wid.as_str());
                let Some(w) = work_def(data, base_id) else {
                    continue;
                };
                if w.get("kind").and_then(DataVal::as_str) != Some("upkept") {
                    continue;
                }
                if layer == 1 && is_layer1_work_dormant(&qi_val, &person, base_id) {
                    continue;
                }
                let entry_snap = if layer == 1 {
                    qi_val
                        .get("layer1")
                        .and_then(|l1| l1.get(&pid_str))
                        .and_then(|m| m.get(&wid))
                        .cloned()
                } else {
                    qi_val.get("layer2").and_then(|m| m.get(&wid)).cloned()
                };
                let Some(entry_val) = entry_snap else {
                    continue;
                };
                if entry_val.get("by").and_then(Value::as_str) == Some("province") {
                    continue;
                }
                let lv = entry_val.get("level").and_then(Value::as_i64).unwrap_or(0);
                if lv <= 0 {
                    continue;
                }
                let is_left =
                    layer == 1 && entry_val.get("left").and_then(Value::as_bool) == Some(true);
                let per = match (
                    w.get("upkeep_site_frac").and_then(DataVal::as_f64),
                    site_base_output,
                ) {
                    (Some(frac), Some(bo)) => frac * bo,
                    _ => w.get("upkeep").and_then(DataVal::as_f64).unwrap_or(0.0),
                };
                let layer_mult = if layer == 1 { 1.0 - cut } else { 1.0 };
                let raw_bill = gmath::snappedf(per * (lv as f64) * layer_mult, 0.000_001);
                let bill = if raw_bill > 0.0 {
                    raw_bill.ceil().max(1.0)
                } else {
                    0.0
                };
                let prev_unpaid = entry_val.get("unpaid").and_then(Value::as_i64).unwrap_or(0);
                let fade_seasons = w
                    .get("fade_seasons")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(2)
                    .max(1);

                let paid = !is_left && db.ledger.balance(&holder) + 1e-9 >= bill;
                if paid && bill > 0.0 {
                    let _ = db.ledger.burn(&holder, bill, &MoneyCause::WorksUpkeep);
                }

                let works_map = if layer == 1 {
                    qi_val
                        .get_mut("layer1")
                        .and_then(Value::as_object_mut)
                        .and_then(|l1| l1.get_mut(&pid_str))
                        .and_then(Value::as_object_mut)
                } else {
                    qi_val.get_mut("layer2").and_then(Value::as_object_mut)
                };
                let Some(works_map) = works_map else {
                    continue;
                };
                if paid {
                    if let Some(obj) = works_map.get_mut(&wid).and_then(Value::as_object_mut) {
                        obj.insert("unpaid".to_owned(), json!(0));
                        qi_dirty = true;
                    }
                } else {
                    let next_unpaid = prev_unpaid + 1;
                    qi_dirty = true;
                    if next_unpaid >= fade_seasons {
                        let next_lv = lv - 1;
                        if next_lv <= 0 {
                            works_map.remove(&wid);
                        } else if let Some(obj) =
                            works_map.get_mut(&wid).and_then(Value::as_object_mut)
                        {
                            obj.insert("unpaid".to_owned(), json!(0));
                            obj.insert("level".to_owned(), json!(next_lv));
                        }
                        if layer == 1 {
                            home_works_changed = true;
                        } else {
                            site_prod_dirty = true;
                        }
                    } else if let Some(obj) = works_map.get_mut(&wid).and_then(Value::as_object_mut)
                    {
                        obj.insert("unpaid".to_owned(), json!(next_unpaid));
                    }
                }
            }
        }

        if qi_dirty {
            let new_prod = site_prod_dirty.then(|| layer2_production_gain(data, &qi_val));
            if let Some(pl) = db.places.get_mut(lid) {
                pl.qi = Some(qi_val);
                if let Some(pg) = new_prod
                    && let Some(site) = pl.site.as_mut().and_then(Value::as_object_mut)
                {
                    site.insert("works_prod".to_owned(), json!(pg));
                }
            }
        }
    }

    if home_works_changed {
        crate::actions::abode_beasts::sync_person_home_works(db, player_id);
    }
}

/// Effective level of `work_id` at `pid`'s home abode regardless of current travel location.
pub(super) fn home_work_eff_at_home(db: &WorldDb, pid: PersonId, work_id: &str) -> i64 {
    let Some(p) = db.people.get(pid) else {
        return 0;
    };
    let lid = parse_prefixed_id::<PlaceId>("l", p.home_id.as_deref().unwrap_or(""));
    let Some(qi) = lid
        .and_then(|l| db.places.get(l))
        .and_then(|x| x.qi.as_ref())
    else {
        return 0;
    };
    let w_key = format!("w:{work_id}");
    let a = qi.get("abode").and_then(|x| x.get("dormant"));
    for arr in [a, p.extras.get("dormant_works")]
        .into_iter()
        .flatten()
        .filter_map(Value::as_array)
    {
        if arr
            .iter()
            .filter_map(Value::as_str)
            .any(|d| d == work_id || d == w_key)
        {
            return 0;
        }
    }
    let l1 = qi
        .get("layer1")
        .and_then(|l| l.get(pid.to_string()))
        .and_then(|m| m.get(work_id));
    if let Some(e) = l1 {
        let lv = e.get("level").and_then(Value::as_i64).unwrap_or(0).max(0);
        return if e.get("left").and_then(Value::as_bool) == Some(true) {
            0
        } else {
            lv
        };
    }
    p.extras
        .get("abode_work_levels")
        .and_then(|m| m.get(work_id))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0)
}
