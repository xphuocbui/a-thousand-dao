//! Seasonal hall level tallies (`ProvinceBuildings.tally_halls`, `RC15-3A-P1-02`).
//!
//! Mirrors `src/gameplay/world/province_buildings.gd:915-998`.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, RegionId, SectId};
use sim_state::{WorldDb, parse_prefixed_id};

use super::buildings::{building_config, visit_buildings};
use super::provinces_events::is_ruined;

/// Resolves whether `kind` is a live hall building and whether it is upkept (`true`) or permanent (`false`).
fn hall_kind_is_upkept(kind: &str) -> Option<bool> {
    let bcfg = building_config();
    if !bcfg.kinds.is_empty() {
        let def = bcfg.kinds.get(kind)?;
        return (def.live && def.value_per_member > 0.0).then_some(def.kind == "upkept");
    }
    match kind {
        "alchemy_hall" | "artifact_forge" | "talisman_hall" | "formation_hall"
        | "meditation_chamber" | "recruitment_hall" => Some(true),
        "scripture_pavilion" => Some(false),
        _ => None,
    }
}

fn halls_value_matches(old: Option<&Value>, next: &OrdMap<String, i64>) -> bool {
    let Some(Value::Object(map)) = old else {
        return false;
    };
    if map.len() != next.len() {
        return false;
    }
    next.iter()
        .all(|(k, &v)| map.get(k).and_then(Value::as_i64) == Some(v))
}

fn halls_to_value(next: &OrdMap<String, i64>) -> Value {
    let mut obj = Map::with_capacity(next.len());
    for (k, &v) in next.iter() {
        obj.insert(k.clone(), json!(v));
    }
    Value::Object(obj)
}

/// Recomputes `sect.halls` and `region.halls` for every live hall building across all provinces.
///
/// Mirrors `province_buildings.gd:915-991`: skips ruined, cancelled, unpaid-upkept, and `level <= 0`
/// buildings (preserving built `level > 0` while `state == "building"`), and leaves unchanged
/// `halls` maps untouched to avoid churning ephemeral rating caches.
pub fn tally_halls(db: &mut WorldDb) {
    let mut seat_of: OrdMap<String, SectId> = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() == Some("active")
            && let Some(hq) = s.hq_place_id.as_deref()
            && !hq.is_empty()
        {
            seat_of.insert(hq.to_owned(), sid);
        }
    }

    let mut next_sect_halls: OrdMap<SectId, OrdMap<String, i64>> = OrdMap::new();
    let mut next_reg_halls: OrdMap<RegionId, OrdMap<String, i64>> = OrdMap::new();

    for (_, prov) in db.provinces.iter() {
        let mut here_sid: Option<SectId> = None;
        for pid in &prov.places {
            if let Some(&sid) = seat_of.get(pid) {
                here_sid = Some(sid);
            }
        }
        let reg_id = parse_prefixed_id::<RegionId>("r", &prov.region_id);

        visit_buildings(prov.buildings.as_ref(), |_, bkind, entry| {
            let Some(is_upkept) = hall_kind_is_upkept(bkind) else {
                return;
            };
            let st = entry
                .get("state")
                .and_then(Value::as_str)
                .unwrap_or("active");
            let lv = entry.get("level").and_then(Value::as_i64).unwrap_or(0);
            if is_ruined(entry) || st == "cancelled" || (st == "unpaid" && is_upkept) || lv <= 0 {
                return;
            }
            if let Some(sid) = here_sid {
                if let Some(sh) = next_sect_halls.get_mut(&sid) {
                    let prev = sh.get(bkind).copied().unwrap_or(0);
                    sh.insert(bkind.to_owned(), prev + lv);
                } else {
                    let mut sh = OrdMap::new();
                    sh.insert(bkind.to_owned(), lv);
                    next_sect_halls.insert(sid, sh);
                }
            }
            if let Some(rid) = reg_id {
                if let Some(rh) = next_reg_halls.get_mut(&rid) {
                    let prev = rh.get(bkind).copied().unwrap_or(0);
                    rh.insert(bkind.to_owned(), prev + lv);
                } else {
                    let mut rh = OrdMap::new();
                    rh.insert(bkind.to_owned(), lv);
                    next_reg_halls.insert(rid, rh);
                }
            }
        });
    }

    let empty = OrdMap::new();
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        let target = next_sect_halls.get(&sid).unwrap_or(&empty);
        if let Some(s) = db.sects.get_mut(sid)
            && !halls_value_matches(s.halls.as_ref(), target)
        {
            s.halls = Some(halls_to_value(target));
        }
    }

    let reg_ids: Vec<RegionId> = db.regions.iter().map(|(id, _)| id).collect();
    for rid in reg_ids {
        let target = next_reg_halls.get(&rid).unwrap_or(&empty);
        if let Some(r) = db.regions.get_mut(rid)
            && !halls_value_matches(r.halls.as_ref(), target)
        {
            r.halls = Some(halls_to_value(target));
        }
    }
}

/// Returns the tallied hall level of `kind` at `sect_id`'s seat (`province_buildings.gd:995`).
#[must_use]
pub fn sect_hall(db: &WorldDb, sect_id: &str, kind: &str) -> i64 {
    let Ok(sid) = sect_id.parse::<SectId>() else {
        return 0;
    };
    db.sects
        .get(sid)
        .and_then(|s| s.halls.as_ref())
        .and_then(|h| h.get(kind))
        .and_then(Value::as_i64)
        .unwrap_or(0)
}
