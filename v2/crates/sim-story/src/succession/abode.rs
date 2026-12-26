//! Abode inheritance helpers for Continue-mode succession (`session_succession.gd`).

use serde_json::{Map, Value, json};
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::{
    beasts::colony_slots_total,
    linh_can::LinhCan,
    rules::field_plots,
    stat_sheet::{SheetContext, build_numeric},
};
use sim_state::WorldDb;

/// Returns `true` when `old_pid`'s abode can legally transfer to `new_pid`, including the
/// `places[home_id].qi["abode"]["owner"]` third-party owner guard so [`inherit_abode`] and
/// [`super::settle_heir_estate`] never disagree (`RC4B-P1-14`, `IC-W14-M2-06`, `IC-W14-M3-05`).
#[must_use]
pub(crate) fn can_inherit_abode(db: &WorldDb, old_pid: PersonId, new_pid: PersonId) -> bool {
    if old_pid == new_pid {
        return false;
    }
    let (prev_grade, prev_home) = db.people.get(old_pid).map_or((0, None), |p| {
        (p.abode_grade.unwrap_or(0), p.home_id.as_deref())
    });
    if prev_grade <= 0 {
        return false;
    }
    let inherited = (prev_grade - 1).max(1);
    let Some(heir) = db.people.get(new_pid) else {
        return false;
    };
    if heir.abode_grade.unwrap_or(0) >= inherited {
        return false;
    }
    let old_str = old_pid.to_string();
    if let Some(home_s) = prev_home
        && let Some(pl_id) = crate::data_cache::parse_place_id_any(home_s)
        && let Some(pl) = db.places.get(pl_id)
        && let Some(existing_owner) = pl
            .qi
            .as_ref()
            .and_then(|q| q.get("abode"))
            .and_then(|a| a.get("owner"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        && existing_owner != old_str
    {
        return false;
    }
    true
}

/// Transfers predecessor abode (grade - 1, min 1) onto `new_pid` when `new_pid` has a lower grade,
/// removing the abode from the predecessor so both never hold it simultaneously (R2-06 P1-23).
/// Also releases `new_pid`'s superseded lower-grade place abode and cleans up non-inherited
/// predecessor abodes owned by `old_pid` (`RC15-4B-P2-12`). Returns `0` when no transfer occurs.
pub fn inherit_abode(db: &mut WorldDb, old_pid: PersonId, new_pid: PersonId) -> i64 {
    let old_str = old_pid.to_string();
    if !can_inherit_abode(db, old_pid, new_pid) {
        if old_pid != new_pid {
            let old_home = db.people.get(old_pid).and_then(|p| p.home_id.clone());
            if let Some(home_s) = old_home.as_deref()
                && release_place_abode_if_owned(db, home_s, &old_str)
                && let Some(old) = db.people.get_mut(old_pid)
            {
                old.abode_grade = Some(0);
                old.abode_slot = None;
                old.home_id = None;
            }
        }
        return 0;
    }
    let (prev_grade, prev_slot, prev_home) = db.people.get(old_pid).map_or((0, None, None), |p| {
        (
            p.abode_grade.unwrap_or(0),
            p.abode_slot.clone(),
            p.home_id.clone(),
        )
    });
    let heir_old_home = db.people.get(new_pid).and_then(|h| h.home_id.clone());
    let inherited = (prev_grade - 1).max(1);
    let mut transferred = false;
    if let Some(heir) = db.people.get_mut(new_pid)
        && heir.abode_grade.unwrap_or(0) < inherited
    {
        heir.abode_grade = Some(inherited);
        heir.abode_slot = prev_slot;
        heir.home_id = prev_home.clone();
        heir.extras
            .insert("abode_reattune_needed".to_owned(), json!(true));
        heir.extras
            .insert("abode_reattune_seasons".to_owned(), json!(1));
        heir.extras
            .insert("abode_inherited_from".to_owned(), Value::String(old_str));
        transferred = true;
    }
    if transferred {
        if let Some(old) = db.people.get_mut(old_pid) {
            old.abode_grade = Some(0);
            old.abode_slot = None;
            old.home_id = None;
        }
        // Release heir's previous lower-grade abode place when upgrading (`RC15-4B-P2-12`).
        if let Some(old_h) = heir_old_home.as_deref()
            && prev_home.as_deref() != Some(old_h)
        {
            let _ = release_place_abode_if_owned(db, old_h, &new_pid.to_string());
        }
        // Sync `places[home_id].qi["abode"]` owner & grade (`RC04-P0-11`).
        if let Some(home_s) = prev_home.as_deref()
            && let Some(pl_id) = crate::data_cache::parse_place_id_any(home_s)
            && let Some(pl) = db.places.get_mut(pl_id)
        {
            let mut qi = pl
                .qi
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            let mut abode = qi
                .get("abode")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            abode.insert("owner".to_owned(), Value::String(new_pid.to_string()));
            abode.insert("grade".to_owned(), json!(inherited));
            qi.insert("abode".to_owned(), Value::Object(abode));
            pl.qi = Some(Value::Object(qi));
        }
        inherited
    } else {
        0
    }
}

/// Advances and settles pending `abode_reattune_*` flags on `heir_pid` (`RC15-4B-P3-10`).
/// Returns `true` when re-attunement completes (clearing both flags), `false` if still pending
/// or no re-attunement was active.
pub fn settle_abode_reattune(db: &mut WorldDb, heir_pid: PersonId) -> bool {
    let Some(p) = db.people.get_mut(heir_pid) else {
        return false;
    };
    let needed = p
        .extras
        .get("abode_reattune_needed")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let rem = p
        .extras
        .get("abode_reattune_seasons")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if !needed && rem <= 0 {
        return false;
    }
    let next_rem = rem - 1;
    if next_rem <= 0 {
        p.extras.shift_remove("abode_reattune_needed");
        p.extras.shift_remove("abode_reattune_seasons");
        true
    } else {
        p.extras
            .insert("abode_reattune_seasons".to_owned(), json!(next_rem));
        false
    }
}

fn release_place_abode_if_owned(db: &mut WorldDb, home_s: &str, owner_str: &str) -> bool {
    let Some(pl_id) = crate::data_cache::parse_place_id_any(home_s) else {
        return false;
    };
    let Some(pl) = db.places.get_mut(pl_id) else {
        return false;
    };
    let owned_here = pl
        .qi
        .as_ref()
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("owner"))
        .and_then(Value::as_str)
        == Some(owner_str);
    if !owned_here {
        return false;
    }
    if let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
        && let Some(ab) = qi.get_mut("abode").and_then(Value::as_object_mut)
    {
        ab.insert("owner".to_owned(), Value::String(String::new()));
        ab.insert("grade".to_owned(), json!(0));
        ab.insert("state".to_owned(), Value::String("ruined".to_owned()));
    }
    if pl.owner_key.as_ref().and_then(Value::as_str) == Some(owner_str) {
        pl.owner_key = None;
    }
    true
}

/// Computes heir field plot cap via `sim_rules::character::rules::field_plots` (`RC15-4B-P2-19`).
pub(super) fn heir_plot_cap(db: &WorldDb, heir_pid: PersonId, eq_ids: &[String]) -> usize {
    let Some(heir) = db.people.get(heir_pid) else {
        return 1;
    };
    let default_gd = GameData::default();
    let cached = crate::data_cache::get_cached_story_data();
    let gd = cached.as_ref().map_or(&default_gd, |c| &c.facts.rules);
    let base_plots = gd
        .session_actions
        .sections
        .get("field")
        .and_then(|f| f.get("base_plots"))
        .and_then(DataVal::as_i64)
        .unwrap_or(3)
        .max(1);
    let lc = LinhCan::from_person(heir);
    let items: Vec<ItemRecord> = eq_ids
        .iter()
        .filter_map(|s| s.parse::<ItemId>().ok())
        .filter_map(|id| db.items.get(id).cloned())
        .collect();
    let sctx = SheetContext {
        items: &items,
        equipped_ids: eq_ids,
        ..SheetContext::default()
    };
    let sheet = build_numeric(heir, gd, &sctx);
    field_plots(&lc, gd, &sheet, base_plots).total.max(1.0) as usize
}

/// Scans global `ascension_ids`, `w_succession_escrow["ascension_heirlooms"]`, and ownerless
/// `ascension_heirloom == true` items (`RC15-4B-P3-10`).
pub(super) fn collect_global_ascension_item_ids(db: &WorldDb) -> Vec<ItemId> {
    let mut ids: Vec<ItemId> = Vec::new();
    let mut push_id = |raw: &str| {
        if let Ok(iid) = raw.trim().parse::<ItemId>()
            && !ids.contains(&iid)
        {
            ids.push(iid);
        }
    };
    if let Some(asc_map) = db.world.extras.get("ascension_ids") {
        for v in asc_map.values() {
            if let Some(s) = v.as_str() {
                push_id(s);
            } else if let Some(arr) = v.as_array() {
                for e in arr {
                    if let Some(s) = e.as_str() {
                        push_id(s);
                    }
                }
            }
        }
    }
    if let Some(esc) = db.world.extras.get("w_succession_escrow")
        && let Some(arr) = esc.get("ascension_heirlooms").and_then(Value::as_array)
    {
        for e in arr {
            if let Some(s) = e.as_str() {
                push_id(s);
            }
        }
    }
    for (iid, it) in db.items.iter() {
        if it.owner_id.as_deref().is_none_or(str::is_empty)
            && !it.lost.unwrap_or(false)
            && it
                .extras
                .get("ascension_heirloom")
                .and_then(Value::as_bool)
                .unwrap_or(false)
            && !ids.contains(&iid)
        {
            ids.push(iid);
        }
    }
    ids
}

fn extract_colony_objects(raw: Option<Value>) -> Vec<Map<String, Value>> {
    match raw {
        Some(Value::Array(arr)) => arr
            .into_iter()
            .filter_map(|v| match v {
                Value::Object(m) => Some(m),
                _ => None,
            })
            .collect(),
        Some(Value::Object(map)) => map
            .into_iter()
            .filter_map(|(k, v)| match v {
                Value::Object(mut m) => {
                    m.entry("id".to_owned()).or_insert_with(|| Value::String(k));
                    Some(m)
                }
                _ => None,
            })
            .collect(),
        _ => Vec::new(),
    }
}

fn colony_species(cd: &Map<String, Value>) -> Option<&str> {
    cd.get("species_id")
        .or_else(|| cd.get("species"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
}

/// Transfers eligible & over-realm heirloom spirit insect colonies to `heir_pid` (`RC15-4B-P1-09`).
pub(super) fn inherit_insect_colonies(
    db: &mut WorldDb,
    heir_pid: PersonId,
    prev_colonies_raw: Option<Value>,
    max_inherit_realm: i64,
) {
    let dead_cols = extract_colony_objects(prev_colonies_raw);
    if dead_cols.is_empty() {
        return;
    }
    let default_gd = GameData::default();
    let cached = crate::data_cache::get_cached_story_data();
    let gd = cached.as_ref().map_or(&default_gd, |c| &c.facts.rules);
    let col_cap = {
        let Some(h) = db.people.get(heir_pid) else {
            return;
        };
        let ngu_thu = h
            .skills
            .as_ref()
            .and_then(|s| s.get("ngu_thu"))
            .map(|v| v.level)
            .or_else(|| h.extras.get("ngu_thu_level").and_then(Value::as_i64))
            .unwrap_or(0);
        let has_pen = h
            .extras
            .get("abode_works")
            .and_then(Value::as_object)
            .is_some_and(|w| {
                w.get("beast_pen")
                    .or_else(|| w.get("linh_thu_vien"))
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    > 0
            })
            || h.home_id
                .as_deref()
                .and_then(crate::data_cache::parse_place_id_any)
                .and_then(|pid| db.places.get(pid))
                .and_then(|pl| pl.qi.as_ref()?.get("abode")?.get("works")?.as_object())
                .is_some_and(|w| {
                    w.get("beast_pen")
                        .or_else(|| w.get("linh_thu_vien"))
                        .and_then(Value::as_i64)
                        .unwrap_or(0)
                        > 0
                });
        let has_cap16 = h
            .extras
            .get("capabilities")
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|v| v.as_i64() == Some(16)))
            || h.extras
                .get("has_cap16")
                .and_then(Value::as_bool)
                .unwrap_or(false);
        colony_slots_total(gd, ngu_thu, has_pen, has_cap16).max(1) as usize
    };

    let existing_raw = db
        .people
        .get_mut(heir_pid)
        .and_then(|h| h.insect_colonies.take());
    let mut heir_cols = extract_colony_objects(existing_raw);
    let mut owned_species: Vec<String> = Vec::new();
    let mut owned_ids: Vec<String> = Vec::new();
    for c in &heir_cols {
        if let Some(sp) = colony_species(c)
            && !owned_species.iter().any(|s| s == sp)
        {
            owned_species.push(sp.to_owned());
        }
        if let Some(id) = c
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            && !owned_ids.iter().any(|s| s == id)
        {
            owned_ids.push(id.to_owned());
        }
    }

    let (mut eligible, mut heirloom) = (Vec::new(), Vec::new());
    for cd in dead_cols {
        let Some(sp) = colony_species(&cd).filter(|s| !s.is_empty()) else {
            continue;
        };
        if owned_species.iter().any(|s| s == sp) {
            continue;
        }
        let tier = cd
            .get("tier")
            .or_else(|| cd.get("realm_index"))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        if tier <= max_inherit_realm {
            eligible.push(cd);
        } else {
            heirloom.push(cd);
        }
    }

    for (batch, locked) in [(eligible, false), (heirloom, true)] {
        for mut cd in batch {
            if heir_cols.len() >= col_cap {
                break;
            }
            let Some(sp) = colony_species(&cd).map(str::to_owned) else {
                continue;
            };
            if owned_species.iter().any(|s| s == &sp) {
                continue;
            }
            let mut cid = cd
                .get("id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            if cid.is_empty() || owned_ids.iter().any(|s| s == &cid) {
                let base = if cid.is_empty() {
                    format!("col_{sp}")
                } else {
                    cid.clone()
                };
                let mut suffix = 2_u32;
                while owned_ids.iter().any(|s| s == &format!("{base}_h{suffix}")) {
                    suffix += 1;
                }
                cid = format!("{base}_h{suffix}");
                cd.insert("id".to_owned(), Value::String(cid.clone()));
            }
            let count = cd
                .get("count")
                .or_else(|| cd.get("population"))
                .and_then(Value::as_i64)
                .unwrap_or(1)
                .max(1);
            let deploy = if locked {
                0
            } else {
                cd.get("deploy_count")
                    .and_then(Value::as_i64)
                    .unwrap_or(count)
                    .clamp(0, count)
            };
            cd.insert(
                "mode".to_owned(),
                Value::String(if locked { "dormant" } else { "maintain" }.to_owned()),
            );
            cd.insert("heirloom_locked".to_owned(), Value::Bool(locked));
            cd.insert("dormant_seasons".to_owned(), json!(0));
            cd.insert("prepaid_feed_lt".to_owned(), json!(0));
            cd.insert("deploy_count".to_owned(), json!(deploy));
            owned_species.push(sp);
            owned_ids.push(cid);
            heir_cols.push(cd);
        }
    }

    if let Some(heir) = db.people.get_mut(heir_pid) {
        heir.insect_colonies = (!heir_cols.is_empty())
            .then(|| Value::Array(heir_cols.into_iter().map(Value::Object).collect()));
    }
}
