//! Great Power promotion, demotion, territory transfer, market detachment, and war settlement
//! extracted from `agency::dynamic_ages_gp` (`RC16-4B-P1-10`).

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, SectId};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use super::score;

/// Applies promotion side-effects when a sect becomes a Great Power:
/// clears `lord_id`, sets `loyalty_state = "independent"`, stamps promotion grace, and assigns
/// seat region when unheld.
pub(super) fn apply_gp_promotion(db: &mut WorldDb, sid: SectId, year: i32) {
    let sk = sid.to_string();
    let seat_region = db
        .sects
        .get(sid)
        .and_then(|s| s.hq_place_id.as_deref())
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl_id| db.places.get(pl_id))
        .and_then(|pl| pl.region_id.clone());
    if let Some(sect) = db.sects.get_mut(sid) {
        sect.kind = Some("great".to_owned());
        sect.lord_id = None;
        sect.loyalty_state = Some(Value::String("independent".to_owned()));
        sect.extras
            .insert("promoted_year".to_owned(), json!(i64::from(year)));
        sect.extras
            .insert("promoted_abs_season".to_owned(), json!(i64::from(year) * 4));
    }
    if let Some(rid) = seat_region {
        for (_, r) in db.regions.iter_mut() {
            if r.id == rid
                && r.holder
                    .as_ref()
                    .and_then(Value::as_str)
                    .is_none_or(str::is_empty)
            {
                r.holder = Some(Value::String(sk.clone()));
            }
        }
    }
}

/// Applies full demotion side-effects when a Great Power falls to minor status (`RC16-4B-P1-10`,
/// oracle `dynamic_ages_engine.gd:2432-2548` + `_settle_demoted_sect_wars`):
/// 1. Picks `best_lord` (best bordering active Great Sect `!= sid`, else strongest active Great Sect).
/// 2. Removes & archives ALL active wars touching `sid` into `ledgers["wars"]` (`outcome = "sect_demoted"`).
/// 3. Reassigns vassal minor sects and transfers all held regions & stray places to `best_lord`.
/// 4. Sweeps `pool:<sid>` + `stash:<sid>` onto `best_lord`'s market pool (zero LT loss) and
///    detaches `mk:<sid>` when `> 1` active market exists.
pub(super) fn apply_gp_demotion(
    db: &mut WorldDb,
    sid: SectId,
    year: i32,
    gp_exit_season: &mut Map<String, Value>,
    ledgers: &mut OrdMap<String, Value>,
) -> String {
    let sk = sid.to_string();
    let best_lord = pick_best_absorbing_lord(db, sid, &sk, ledgers);

    // 1. Cleanly remove and archive every active war touching `sid`.
    settle_demoted_sect_wars(db, &sk, year, ledgers);

    // 2. Reassign vassal minor sects to `best_lord` (or make independent if none).
    let vassal_ids: Vec<SectId> = db
        .sects
        .iter()
        .filter(|&(vid, vs)| {
            vid != sid
                && vs.status.as_deref().unwrap_or("active") == "active"
                && vs.lord_id.as_deref() == Some(sk.as_str())
        })
        .map(|(vid, _)| vid)
        .collect();
    for vid in vassal_ids {
        if let Some(vs) = db.sects.get_mut(vid) {
            if let Some(ref lord) = best_lord {
                vs.lord_id = Some(lord.clone());
            } else {
                vs.lord_id = None;
                vs.loyalty_state = Some(Value::String("independent".to_owned()));
            }
        }
    }

    // 3. Transfer all held regions and any stray held/territory places to `best_lord`.
    let mut held_rids: Vec<String> = db
        .regions
        .iter()
        .filter(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(sk.as_str()))
        .map(|(_, r)| r.id.clone())
        .filter(|id| !id.is_empty())
        .collect();
    held_rids.sort();
    held_rids.dedup();
    if let Some(ref lord) = best_lord {
        for rid_s in &held_rids {
            let _ = sim_world::provinces::map_change::transfer(
                db,
                rid_s,
                lord,
                year,
                0,
                "sect_demoted",
            );
        }
        let mut stray_pids: Vec<String> = db
            .places
            .iter()
            .filter(|(_, pl)| {
                pl.holder.as_ref().and_then(Value::as_str) == Some(sk.as_str())
                    || pl.territory.as_ref().and_then(Value::as_str) == Some(sk.as_str())
            })
            .map(|(_, pl)| pl.id.clone())
            .filter(|id| !id.is_empty())
            .collect();
        stray_pids.sort();
        for pid_s in &stray_pids {
            let _ = sim_world::provinces::map_change::transfer(
                db,
                pid_s,
                lord,
                year,
                0,
                "sect_demoted",
            );
        }
        if let Ok(lord_sid) = lord.parse::<SectId>()
            && let Some(lord_rec) = db.sects.get_mut(lord_sid)
        {
            for rid_s in &held_rids {
                if !lord_rec.regions.iter().any(|r| r == rid_s) {
                    lord_rec.regions.push(rid_s.clone());
                }
            }
        }
    }

    // 4. Detach `mk:<sid>` and sweep `pool:<sid>` / `stash:<sid>` onto `best_lord`'s active pool.
    detach_demoted_sect_market(db, sid, &sk, best_lord.as_deref());

    // 5. Finalize demoted sect fields.
    if let Some(sect) = db.sects.get_mut(sid) {
        sect.kind = Some("minor".to_owned());
        sect.regions.clear();
        sect.wars = Some(Value::Array(Vec::new()));
        sect.truce = Some(Value::Object(Map::new()));
        if let Some(rel) = sect.relation.as_mut().and_then(Value::as_object_mut) {
            for v in rel.values_mut() {
                if v.as_str() == Some("war") {
                    *v = Value::String("peace".to_owned());
                }
            }
        }
        if let Some(ref lord) = best_lord {
            sect.lord_id = Some(lord.clone());
            sect.loyalty_state = Some(Value::String("loyal".to_owned()));
        } else {
            sect.lord_id = None;
            sect.loyalty_state = Some(Value::String("independent".to_owned()));
        }
    }
    gp_exit_season.insert(sk, json!(i64::from(year) * 4));
    best_lord.unwrap_or_default()
}

fn pick_best_absorbing_lord(
    db: &WorldDb,
    sid: SectId,
    sk: &str,
    ledgers: &OrdMap<String, Value>,
) -> Option<String> {
    let att_map = db
        .sects
        .get(sid)
        .and_then(|s| s.attitude.as_ref())
        .and_then(Value::as_object);
    let mut bordering: OrdMap<String, ()> = OrdMap::new();
    // Collect bordering great sects from adjacent places/regions (`region.extras["neighbors"]` + `place.neighbors` + HQ region holder).
    let mut own_regions: OrdMap<String, ()> = OrdMap::new();
    for (_, r) in db.regions.iter() {
        if r.holder.as_ref().and_then(Value::as_str) == Some(sk) {
            own_regions.insert(r.id.clone(), ());
        }
    }
    if let Some(hq_reg) = db
        .sects
        .get(sid)
        .and_then(|s| s.hq_place_id.as_deref())
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl_id| db.places.get(pl_id))
        .and_then(|pl| pl.region_id.as_deref())
    {
        own_regions.insert(hq_reg.to_owned(), ());
    }
    for (_, r) in db.regions.iter() {
        if !own_regions.contains_key(&r.id) {
            continue;
        }
        if let Some(holder) = r.holder.as_ref().and_then(Value::as_str)
            && !holder.is_empty()
            && holder != sk
        {
            bordering.insert(holder.to_owned(), ());
        }
        if let Some(nbrs) = r.extras.get("neighbors").and_then(Value::as_array) {
            for nv in nbrs {
                if let Some(nid) = nv.as_str()
                    && let Ok(nrid) = nid.parse::<sim_core::RegionId>()
                    && let Some(nr) = db.regions.get(nrid)
                    && let Some(nh) = nr.holder.as_ref().and_then(Value::as_str)
                    && !nh.is_empty()
                    && nh != sk
                {
                    bordering.insert(nh.to_owned(), ());
                }
            }
        }
    }

    let mut reg_counts: OrdMap<SectId, usize> = OrdMap::new();
    for (_, r) in db.regions.iter() {
        if let Some(hs) = r.holder.as_ref().and_then(Value::as_str)
            && let Ok(osid) = hs.parse::<SectId>()
        {
            let prev = reg_counts.get(&osid).copied().unwrap_or(0);
            reg_counts.insert(osid, prev + 1);
        }
    }

    let mut candidates: Vec<(bool, f64, f64, SectId)> = Vec::new();
    for (oid, os) in db.sects.iter() {
        if oid == sid
            || os.status.as_deref().unwrap_or("active") != "active"
            || os.kind.as_deref() != Some("great")
        {
            continue;
        }
        let osk = oid.to_string();
        let is_border = bordering.contains_key(&osk);
        let att = att_map
            .and_then(|m| m.get(&osk))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let regs = reg_counts.get(&oid).copied().unwrap_or(0);
        let (pw, _) = score::compute_power_score_with_regs(db, oid, regs, Some(ledgers));
        candidates.push((is_border, att, pw, oid));
    }
    candidates.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.total_cmp(&a.1))
            .then_with(|| b.2.total_cmp(&a.2))
            .then_with(|| a.3.cmp_numeric(b.3))
    });
    candidates.first().map(|c| c.3.to_string())
}

fn detach_demoted_sect_market(db: &mut WorldDb, sid: SectId, sk: &str, best_lord: Option<&str>) {
    let own_mid = format!("mk:{sk}");
    if !db.markets.contains_key(&own_mid) {
        return;
    }
    let active_markets: Vec<String> = db
        .markets
        .iter()
        .filter(|(k, m)| {
            k.starts_with("mk:")
                && *k != "mk_links"
                && m.fields.get("detached").and_then(Value::as_bool) != Some(true)
        })
        .map(|(k, _)| k.clone())
        .collect();
    if active_markets.len() <= 1 {
        return;
    }

    let hq_id = db
        .sects
        .get(sid)
        .and_then(|s| s.hq_place_id.clone())
        .unwrap_or_default();
    let mut to_cancel: Vec<String> = db
        .auctions
        .iter()
        .filter(|(_, a)| {
            (a.status == "announced" || a.status == "open")
                && (a.holder_sect_id == sk
                    || a.market_sect_id == sk
                    || a.extras.get("sect_id").and_then(Value::as_str) == Some(sk)
                    || (!hq_id.is_empty() && a.place_id == hq_id))
        })
        .map(|(aid, a)| {
            if a.id.is_empty() {
                aid.to_string()
            } else {
                a.id.clone()
            }
        })
        .collect();
    to_cancel.sort();
    to_cancel.dedup();
    for aid in to_cancel {
        let _ = sim_world::auctions::cancel_auction(db, &aid, "sect_fallen");
    }

    let dest_sid = best_lord
        .filter(|l| {
            !l.is_empty()
                && *l != sk
                && db.markets.get(&format!("mk:{l}")).is_some_and(|m| {
                    m.fields.get("detached").and_then(Value::as_bool) != Some(true)
                })
        })
        .map(str::to_owned)
        .or_else(|| {
            active_markets
                .iter()
                .filter_map(|k| k.strip_prefix("mk:"))
                .find(|k| *k != sk)
                .map(str::to_owned)
        })
        .or_else(|| {
            crate::quests::stage_items::resolve_active_market_fallback(
                db,
                (!hq_id.is_empty()).then_some(hq_id.as_str()),
            )
            .filter(|k| k != sk)
        });

    if let Some(ref dst) = dest_sid {
        let dest_pool = Holder::Pool(MarketKey(dst.clone()));
        for src in [
            Holder::Pool(MarketKey(sk.to_owned())),
            Holder::Stash(MarketKey(sk.to_owned())),
        ] {
            let bal = db.ledger.balance(&src).max(0.0);
            if bal > 1e-9 {
                let _ = db.ledger.transfer(
                    &src,
                    &dest_pool,
                    bal,
                    &MoneyCause::Moved("sect_demoted".to_owned()),
                );
            }
        }
        let moved_regs: Vec<(String, Value)> = match db
            .markets
            .get(&own_mid)
            .and_then(|m| m.fields.get("regions"))
        {
            Some(Value::Object(obj)) => obj
                .iter()
                .filter(|(k, _)| !k.is_empty())
                .map(|(k, v)| {
                    let val = if v.is_object() {
                        v.clone()
                    } else {
                        json!({"acc": 1.0})
                    };
                    (k.clone(), val)
                })
                .collect(),
            Some(Value::Array(arr)) => arr
                .iter()
                .filter_map(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(|r| (r.to_owned(), json!({"acc": 1.0})))
                .collect(),
            _ => Vec::new(),
        };
        if !moved_regs.is_empty()
            && let Some(dst_mk) = db.markets.get_mut(&format!("mk:{dst}"))
        {
            match dst_mk.fields.get_mut("regions") {
                Some(Value::Object(dst_obj)) => {
                    for (r, val) in moved_regs {
                        dst_obj.entry(r).or_insert(val);
                    }
                }
                Some(Value::Array(dst_arr)) => {
                    for (r, _) in moved_regs {
                        if !dst_arr.iter().any(|v| v.as_str() == Some(r.as_str())) {
                            dst_arr.push(Value::String(r));
                        }
                    }
                }
                _ => {
                    let mut dst_obj = Map::new();
                    for (r, val) in moved_regs {
                        dst_obj.entry(r).or_insert(val);
                    }
                    dst_mk
                        .fields
                        .insert("regions".to_owned(), Value::Object(dst_obj));
                }
            }
        }
    }

    let _ = db.markets.shift_remove(&own_mid);
    if let Some(lk_rec) = db.markets.get_mut("mk_links") {
        if let Some(Value::Array(links)) = lk_rec.fields.get_mut("links") {
            links.retain(|raw_l| {
                raw_l.as_object().is_none_or(|ld| {
                    ld.get("a").and_then(Value::as_str) != Some(own_mid.as_str())
                        && ld.get("b").and_then(Value::as_str) != Some(own_mid.as_str())
                })
            });
        }
        let _ = lk_rec.fields.shift_remove("sig");
    } else {
        sim_world::economy::world_economy::invalidate_market_links_cache(db);
    }
}

fn settle_demoted_sect_wars(
    db: &mut WorldDb,
    sk: &str,
    year: i32,
    ledgers: &mut OrdMap<String, Value>,
) {
    let mut opponents: Vec<String> = Vec::new();
    let mut archived_rows: Vec<Value> = Vec::new();
    if let Some(Value::Array(wars)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars")) {
        let mut kept: Vec<Value> = Vec::with_capacity(wars.len());
        for w in wars.drain(..) {
            let Some(obj) = w.as_object() else {
                kept.push(w);
                continue;
            };
            let wa = first_str(obj, &["a", "attacker", "attacker_id", "side_a"]);
            let wd = first_str(obj, &["d", "defender", "defender_id", "side_b", "b"]);
            if wa == sk || wd == sk {
                let opp = if wa == sk { wd } else { wa };
                if !opp.is_empty() && !opponents.iter().any(|o| o == opp) {
                    opponents.push(opp.to_owned());
                }
                let mut arch = obj.clone();
                let wid = arch
                    .get("id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                if !wid.is_empty() {
                    arch.insert("war_id".to_owned(), Value::String(wid.clone()));
                    arch.insert(
                        "source_id".to_owned(),
                        Value::String(format!("w_wars:{wid}")),
                    );
                }
                arch.insert("status".to_owned(), Value::String("ended".to_owned()));
                arch.insert("end_year".to_owned(), json!(year));
                arch.insert("end_season".to_owned(), json!(0));
                arch.insert(
                    "outcome".to_owned(),
                    Value::String("sect_demoted".to_owned()),
                );
                arch.insert(
                    "treaty_kind".to_owned(),
                    Value::String("sect_demoted".to_owned()),
                );
                archived_rows.push(Value::Object(arch));
            } else {
                kept.push(w);
            }
        }
        *wars = kept;
    }

    if !archived_rows.is_empty() {
        let mut ledger_wars = ledgers
            .get("wars")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        for row in archived_rows {
            let wid = row.get("id").and_then(Value::as_str).unwrap_or("");
            if !wid.is_empty()
                && let Some(pos) = ledger_wars
                    .iter()
                    .position(|x| x.get("id").and_then(Value::as_str) == Some(wid))
            {
                ledger_wars[pos] = row;
            } else {
                ledger_wars.push(row);
            }
        }
        ledgers.insert("wars".to_owned(), Value::Array(ledger_wars));
    }

    // Clear opponent & any stray war back-references across all other sects.
    let other_sids: Vec<SectId> = db
        .sects
        .iter()
        .filter_map(|(id, s)| {
            let id_s = id.to_string();
            if id_s == sk {
                return None;
            }
            let in_opp = opponents.iter().any(|o| o == &id_s);
            let in_wars = s
                .wars
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|a| a.iter().any(|v| v.as_str() == Some(sk)));
            let in_rel = s
                .relation
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|m| m.get(sk).and_then(Value::as_str) == Some("war"));
            (in_opp || in_wars || in_rel).then_some(id)
        })
        .collect();
    for osid in other_sids {
        if let Some(opp) = db.sects.get_mut(osid) {
            if let Some(arr) = opp.wars.as_mut().and_then(Value::as_array_mut) {
                arr.retain(|v| v.as_str() != Some(sk));
            }
            let rel = opp
                .relation
                .get_or_insert_with(|| Value::Object(Map::new()));
            if let Some(rm) = rel.as_object_mut() {
                rm.insert(sk.to_owned(), Value::String("peace".to_owned()));
            }
            let tr = opp.truce.get_or_insert_with(|| Value::Object(Map::new()));
            if let Some(tm) = tr.as_object_mut() {
                tm.insert(sk.to_owned(), json!(0));
            }
        }
    }
}

fn first_str<'a>(obj: &'a Map<String, Value>, keys: &[&str]) -> &'a str {
    keys.iter()
        .find_map(|k| {
            obj.get(*k)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
}
