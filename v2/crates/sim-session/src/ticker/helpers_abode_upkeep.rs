//! `MapWorks.upkeep` all-or-nothing billing, Layer-1 Earth (`tho`) purity discount,
//! `unpaid`/`fade_seasons` level decay (`RC17-5B-07`; mirrors `map_works.gd:329-375`),
//! standing abode formation yearly upkeep (`formations::upkeep_with_gp`), and recurring
//! rented-residence rent with 2-season grace (`T-045` / `RC-034`).

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, gmath};
use sim_data::{DataVal, GameData, PersonRecord, PlaceRecord};
use sim_rules::character::LinhCan;
use sim_rules::crafting::formations::{TuLinhUpkeepDiscount, upkeep_with_gp};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};
use sim_world::provinces::cave_abode::{slots as abode_slots, work_def};
use sim_world::provinces::{check_gp_access, is_gp_complete_active, is_layer1_work_dormant};

/// Consecutive unpaid seasons before a rented residence lapses to a free grade-1 room.
const RESIDENCE_RENT_GRACE_SEASONS: i64 = 2;

fn person_holder(db: &WorldDb, player_id: PersonId) -> Holder {
    if db.ledger.player_id() == Some(player_id) {
        Holder::Player
    } else {
        Holder::Npc(player_id)
    }
}

fn fade_formations_map(
    map: &mut serde_json::Map<String, Value>,
    active_levels: &OrdMap<String, i64>,
) {
    for (fid, &lv) in active_levels.iter() {
        if lv <= 1 {
            map.remove(fid);
        } else {
            map.insert(fid.clone(), json!(lv - 1));
        }
    }
}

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
///
/// Returns `true` when any active non-left Layer-1 home work missed upkeep this season
/// (`RC-W2D-07` unified `SeasonOutcome.upkeep_shortfall` contract).
pub(super) fn step_player_abode_works_upkeep(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
) -> bool {
    let Some(data) = gd else {
        return false;
    };
    let Some(person) = db.people.get(player_id).cloned() else {
        return false;
    };
    if !person.alive {
        return false;
    }
    let pid_str = player_id.to_string();
    let tho_cut_per = data
        .map_works
        .config
        .get("tho_upkeep_cut_per_purity")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.004);
    let tho = LinhCan::from_person(&person).purity("tho").max(0.0);
    let cut = (tho * tho_cut_per).clamp(0.0, 0.9);
    let holder = person_holder(db, player_id);

    let mut place_ids: Vec<PlaceId> = db.places.iter().map(|(lid, _)| lid).collect();
    place_ids.sort_by(|a, b| a.cmp_numeric(*b));

    let mut home_works_changed = false;
    let mut layer1_shortfall = false;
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
                if layer == 1
                    && is_layer1_work_dormant(
                        Some(&qi_val),
                        &pid_str,
                        person.extras.get("dormant_works"),
                        &wid,
                    )
                {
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
                    if layer == 1 && !is_left {
                        layer1_shortfall = true;
                    }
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
    layer1_shortfall
}

fn is_formation_dormant(
    qi: Option<&Value>,
    pid_str: &str,
    person: &PersonRecord,
    fid: &str,
) -> bool {
    let f_key = format!("f:{fid}");
    let check = |v: Option<&Value>| {
        v.and_then(Value::as_array).is_some_and(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .any(|d| d == fid || d == f_key)
        })
    };
    check(
        qi.and_then(|q| q.get("abode"))
            .and_then(|a| a.get("dormant")),
    ) || check(
        qi.and_then(|q| q.get("residences"))
            .and_then(|r| r.get(pid_str))
            .and_then(|rec| rec.get("dormant")),
    ) || check(person.extras.get("dormant_works"))
}

fn collect_active_formation_levels(
    db: &WorldDb,
    person: &PersonRecord,
) -> (Option<PlaceId>, OrdMap<String, i64>) {
    let Some(home_id) = person.home_id.as_deref().filter(|s| !s.is_empty()) else {
        return (None, OrdMap::new());
    };
    let home_lid = parse_prefixed_id::<PlaceId>("l", home_id);
    let home_qi = home_lid
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref());
    let mut active_levels: OrdMap<String, i64> = OrdMap::new();
    if let Some(fmap) = person.formations.as_ref().and_then(Value::as_object) {
        for (fid, v) in fmap {
            let lv = v
                .as_i64()
                .or_else(|| v.get("level").and_then(Value::as_i64))
                .unwrap_or(0);
            if lv <= 0 || is_formation_dormant(home_qi, &person.id, person, fid) {
                continue;
            }
            active_levels.insert(fid.clone(), lv);
        }
    }
    (home_lid, active_levels)
}

/// Computes the exact yearly upkeep (whole LT) for `person`'s active non-dormant standing
/// formations via [`upkeep_with_gp`], shared by the seasonal ticker and `AbodeDetailView`
/// (`RC-W2D-08` SSOT).
#[must_use]
pub(crate) fn compute_player_formations_yearly_upkeep(
    db: &WorldDb,
    data: &GameData,
    person: &PersonRecord,
) -> i64 {
    let Some(home_id) = person.home_id.as_deref().filter(|s| !s.is_empty()) else {
        return 0;
    };
    let (_, active_levels) = collect_active_formation_levels(db, person);
    if active_levels.is_empty() {
        return 0;
    }
    let tho = LinhCan::from_person(person).purity("tho").max(0.0);
    let skill_key = data
        .crafting_formations
        .config
        .get("skill")
        .and_then(DataVal::as_str)
        .unwrap_or("tran_phap");
    let tran_lv = person
        .skills
        .as_ref()
        .and_then(|s| s.get(skill_key))
        .map_or(0, |s| s.level)
        .max(0);
    let cap_lv = tran_lv + 1;
    let has_cap15 = sim_rules::dao::person_capabilities(person).contains(&15);
    let cap15_upkeep_mult = if has_cap15 {
        sim_rules::dao::capability_param_f64(data, 15, "upkeep_mult", 2.0)
    } else {
        1.0
    };
    let pid_opt = person.id.parse::<PersonId>().ok();
    let tu_linh_gp = pid_opt
        .and_then(|pid| {
            db.great_projects.get(home_id).filter(|rec| {
                rec.kind == "tu_linh_dai_tran"
                    && is_gp_complete_active(rec)
                    && check_gp_access(db, rec, pid).is_ok()
            })
        })
        .map(|rec| {
            let perk = data
                .great_projects
                .kinds
                .get_by_key("tu_linh_dai_tran")
                .map(|k| &k.perk);
            let c = perk
                .and_then(|p| p.get("layer1_array_upkeep_c"))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.20)
                .max(0.0);
            let min_upkeep = perk
                .and_then(|p| p.get("layer1_array_upkeep_min"))
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(1);
            let mult = 1.0 / (1.0 + c * (1.0 + rec.refinement.max(0) as f64));
            TuLinhUpkeepDiscount {
                active: true,
                mult,
                min_upkeep,
            }
        });
    upkeep_with_gp(
        data,
        &active_levels,
        tho,
        cap_lv,
        cap15_upkeep_mult,
        has_cap15,
        tu_linh_gp,
    )
}

/// Bills yearly standing-formation upkeep via [`upkeep_with_gp`] (`T-045` / `RC-034`,
/// `design/gdd/formations.md` Rule 14).
///
/// Burns exact whole stones under [`MoneyCause::Abode`] when affordable; when the player purse
/// cannot cover the full bill, leaves the purse untouched (zero partial drain), gracefully fades
/// each active non-dormant standing array by `-1` level (removing at `0`), and returns
/// `(0.0, true)` to signal `SeasonOutcome.upkeep_shortfall` (`RC-W2D-07`).
pub(crate) fn step_player_formations_upkeep(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
) -> (f64, bool) {
    let Some(data) = gd else {
        return (0.0, false);
    };
    let Some(person) = db.people.get(player_id).cloned() else {
        return (0.0, false);
    };
    if !person.alive {
        return (0.0, false);
    }
    let pid_str = player_id.to_string();
    let (home_lid, active_levels) = collect_active_formation_levels(db, &person);
    if active_levels.is_empty() {
        return (0.0, false);
    }
    let bill = compute_player_formations_yearly_upkeep(db, data, &person);
    if bill <= 0 {
        return (0.0, false);
    }
    let holder = person_holder(db, player_id);
    let bill_f = bill as f64;
    if db.ledger.balance(&holder) + 1e-9 >= bill_f {
        let burned = db
            .ledger
            .burn(&holder, bill_f, &MoneyCause::Abode)
            .unwrap_or(0.0);
        return (burned, false);
    }

    // Graceful fade on unpaid yearly tick: drop each active formation by 1 level in array-id order.
    if let Some(p_mut) = db.people.get_mut(player_id)
        && let Some(fmap) = p_mut.formations.as_mut().and_then(Value::as_object_mut)
    {
        fade_formations_map(fmap, &active_levels);
        if fmap.is_empty() {
            p_mut.formations = None;
        }
    }
    if let Some(lid) = home_lid
        && let Some(pl) = db.places.get_mut(lid)
        && let Some(qi_obj) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        let target_map = if pl.kind.as_deref() == Some("abode") {
            qi_obj
                .get_mut("abode")
                .and_then(|a| a.get_mut("formations"))
                .and_then(Value::as_object_mut)
        } else {
            qi_obj
                .get_mut("layer1")
                .and_then(|l1| l1.get_mut(&pid_str))
                .and_then(|m| m.get_mut("formations"))
                .and_then(Value::as_object_mut)
        };
        if let Some(fobj) = target_map {
            fade_formations_map(fobj, &active_levels);
        }
    }
    (0.0, true)
}

fn push_excess_residence_works_dormant(
    qi_obj: &mut serde_json::Map<String, Value>,
    pid_str: &str,
    person: &PersonRecord,
    slot_cap: usize,
) {
    let mut existing_dormant: Vec<String> = qi_obj
        .get("residences")
        .and_then(|r| r.get(pid_str))
        .and_then(|rec| rec.get("dormant"))
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let is_dormant = |k: &str, list: &[String]| {
        let bare = k
            .strip_prefix("w:")
            .or_else(|| k.strip_prefix("f:"))
            .unwrap_or(k);
        list.iter().any(|d| d == k || d == bare)
    };
    let mut active: Vec<String> = Vec::new();
    if let Some(mine) = qi_obj
        .get("layer1")
        .and_then(|l1| l1.get(pid_str))
        .and_then(Value::as_object)
    {
        for (wid, entry) in mine {
            if wid == "formations" {
                continue;
            }
            let lv = entry.get("level").and_then(Value::as_i64).unwrap_or(0);
            let left = entry.get("left").and_then(Value::as_bool).unwrap_or(false);
            let k = format!("w:{wid}");
            if lv > 0 && !left && !is_dormant(&k, &existing_dormant) {
                active.push(k);
            }
        }
    }
    if let Some(fmap) = person.formations.as_ref().and_then(Value::as_object) {
        for (fid, v) in fmap {
            let lv = v
                .as_i64()
                .or_else(|| v.get("level").and_then(Value::as_i64))
                .unwrap_or(0);
            let k = format!("f:{fid}");
            if lv > 0 && !is_dormant(&k, &existing_dormant) && !active.contains(&k) {
                active.push(k);
            }
        }
    }
    active.sort();
    while active.len() > slot_cap {
        if let Some(sleep_k) = active.pop() {
            existing_dormant.push(sleep_k);
        }
    }
    if let Some(rec) = qi_obj
        .get_mut("residences")
        .and_then(Value::as_object_mut)
        .and_then(|r| r.get_mut(pid_str))
        .and_then(Value::as_object_mut)
    {
        rec.insert(
            "dormant".to_owned(),
            Value::Array(existing_dormant.into_iter().map(Value::String).collect()),
        );
    }
}

/// Bills recurring seasonal rent for a player's rented residence (`place.qi["residences"][pid]`)
/// with a 2-season grace period (`T-045` / `RC-034`, `cave-abode-built.md`).
///
/// Exempts purchased (`own: true`), free starting (`origin: true`), and sect-provided
/// (`sect_housing: true`) rooms, as well as the season in which rent was already paid upfront.
/// Burns rent via [`MoneyCause::Abode`]; after 2 consecutive unpaid seasons, demotes the lease
/// to a free grade-1 room (`origin: true`, `rent: 0`, `slots(1)` cap with excess works dormant).
pub(crate) fn step_player_residence_rent(
    db: &mut WorldDb,
    player_id: PersonId,
    settled_abs_season: i64,
) -> (f64, bool) {
    let Some(person) = db.people.get(player_id).cloned() else {
        return (0.0, false);
    };
    if !person.alive {
        return (0.0, false);
    }
    let Some(home_id) = person.home_id.as_deref().filter(|s| !s.is_empty()) else {
        return (0.0, false);
    };
    let Some(home_lid) = parse_prefixed_id::<PlaceId>("l", home_id) else {
        return (0.0, false);
    };
    let pid_str = player_id.to_string();
    let Some((rent, prev_unpaid, landlord_sid)) = db.places.get(home_lid).and_then(|pl| {
        if pl.kind.as_deref() == Some("abode") {
            return None;
        }
        let rec = pl
            .qi
            .as_ref()?
            .get("residences")?
            .get(&pid_str)?
            .as_object()?;
        if rec.get("own").and_then(Value::as_bool) == Some(true)
            || rec.get("origin").and_then(Value::as_bool) == Some(true)
            || rec.get("sect_housing").and_then(Value::as_bool) == Some(true)
        {
            return None;
        }
        if rec.get("rent_paid_season").and_then(Value::as_i64) == Some(settled_abs_season) {
            return None;
        }
        let rent = rec
            .get("rent")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .round();
        if !rent.is_finite() || rent <= 0.0 {
            return None;
        }
        let unpaid = rec
            .get("rent_unpaid")
            .or_else(|| rec.get("unpaid"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0);
        let landlord = pl
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| pl.sect_id.as_deref().filter(|s| !s.is_empty()))
            .and_then(|s| s.parse::<sim_core::SectId>().ok())
            .filter(|&sid| {
                db.sects
                    .get(sid)
                    .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
            });
        Some((rent, unpaid, landlord))
    }) else {
        return (0.0, false);
    };

    let holder = person_holder(db, player_id);
    if db.ledger.balance(&holder) + 1e-9 >= rent {
        // RC-W2D-05 (F-11A): pay active landlord sect when present (matching `op_take_residence`),
        // otherwise burn directly under `MoneyCause::Abode`.
        let paid = if let Some(lsid) = landlord_sid {
            db.ledger
                .transfer(&holder, &Holder::Sect(lsid), rent, &MoneyCause::Abode)
                .unwrap_or(0.0)
        } else {
            db.ledger
                .burn(&holder, rent, &MoneyCause::Abode)
                .unwrap_or(0.0)
        };
        if let Some(pl) = db.places.get_mut(home_lid)
            && let Some(rec) = pl
                .qi
                .as_mut()
                .and_then(|q| q.get_mut("residences"))
                .and_then(Value::as_object_mut)
                .and_then(|r| r.get_mut(&pid_str))
                .and_then(Value::as_object_mut)
        {
            rec.insert("rent_unpaid".to_owned(), json!(0));
            rec.insert("unpaid".to_owned(), json!(0));
            rec.insert("rent_paid_season".to_owned(), json!(settled_abs_season));
            rec.insert("rent_paid_amount".to_owned(), json!(rent as i64));
        }
        if let Some(p_mut) = db.people.get_mut(player_id) {
            p_mut.abode_unpaid = Some(0);
        }
        return (paid, false);
    }

    // Short purse: all-or-nothing (zero partial drain) + 2-season grace before lease lapse.
    let next_unpaid = prev_unpaid + 1;
    let lapsed = next_unpaid >= RESIDENCE_RENT_GRACE_SEASONS;
    if let Some(pl) = db.places.get_mut(home_lid)
        && let Some(qi_obj) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        if let Some(rec) = qi_obj
            .get_mut("residences")
            .and_then(Value::as_object_mut)
            .and_then(|r| r.get_mut(&pid_str))
            .and_then(Value::as_object_mut)
        {
            if lapsed {
                rec.insert("grade".to_owned(), json!(1));
                rec.insert("rent".to_owned(), json!(0));
                rec.insert("own".to_owned(), Value::Bool(false));
                rec.insert("origin".to_owned(), Value::Bool(true));
                rec.insert("lease_lapsed".to_owned(), Value::Bool(true));
                rec.insert("rent_unpaid".to_owned(), json!(0));
                rec.insert("unpaid".to_owned(), json!(0));
            } else {
                rec.insert("rent_unpaid".to_owned(), json!(next_unpaid));
                rec.insert("unpaid".to_owned(), json!(next_unpaid));
            }
        }
        if lapsed {
            let cap = abode_slots(1).max(1) as usize;
            push_excess_residence_works_dormant(qi_obj, &pid_str, &person, cap);
        }
    }
    if let Some(p_mut) = db.people.get_mut(player_id) {
        if lapsed {
            p_mut.extras.insert("residence_grade".to_owned(), json!(1));
            p_mut.abode_unpaid = Some(0);
        } else {
            p_mut.abode_unpaid = Some(next_unpaid);
        }
    }
    (0.0, true)
}

/// Runs post-`s1_begin_season` player residence rent (seasonal) and standing formation upkeep
/// (yearly on Spring rollover), returning `true` when either incurs an upkeep shortfall
/// (`RC-W2D-07` unified `SeasonOutcome.upkeep_shortfall` contract).
pub(super) fn step_player_formations_and_rent_upkeep(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
    yearly_tick: bool,
    settled_abs_season: i64,
) -> bool {
    let (_, rent_shortfall) = step_player_residence_rent(db, player_id, settled_abs_season);
    let form_shortfall = if yearly_tick {
        step_player_formations_upkeep(db, gd, player_id).1
    } else {
        false
    };
    rent_shortfall || form_shortfall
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
    let pid_str = pid.to_string();
    if is_layer1_work_dormant(Some(qi), &pid_str, p.extras.get("dormant_works"), work_id) {
        return 0;
    }
    let l1 = qi
        .get("layer1")
        .and_then(|l| l.get(&pid_str))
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
