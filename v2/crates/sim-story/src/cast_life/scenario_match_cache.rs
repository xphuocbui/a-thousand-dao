//! Precomputed per-season lookup cache extracted from `cast_life::scenario_match` (`<= 780` LOC).

use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_state::WorldDb;

/// Precomputed per-season lookup tables eliminating repeated JSON/region/war/claim scans.
pub(crate) struct SeasonMatchCache {
    persisted_claims: OrdMap<PersonId, String>,
    place_region: Vec<Option<(u32, Option<i64>)>>,
    war_enemies_by_sect: OrdMap<String, Vec<String>>,
}

impl SeasonMatchCache {
    pub(crate) fn build(db: &WorldDb, abs_season: i64, war_pairs: &[(String, String)]) -> Self {
        let mut persisted_claims = OrdMap::new();
        if let Some(claims_obj) = db
            .world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims"))
            .and_then(Value::as_object)
        {
            for (k, e) in claims_obj {
                let active = e
                    .get("until_season")
                    .and_then(Value::as_i64)
                    .is_none_or(|u| u >= abs_season);
                if active && let Ok(pid) = k.parse::<PersonId>() {
                    let owner_ref = e
                        .get("ref_id")
                        .or_else(|| e.get("ref"))
                        .or_else(|| e.get("owner"))
                        .and_then(Value::as_str)
                        .unwrap_or("");
                    persisted_claims.insert(pid, owner_ref.to_owned());
                }
            }
        }

        let mut reg_map: OrdMap<&str, (u32, Option<i64>)> = OrdMap::new();
        let mut next_reg_idx = 0_u32;
        for (_, rg) in db.regions.iter() {
            if !reg_map.contains_key(rg.id.as_str()) {
                reg_map.insert(rg.id.as_str(), (next_reg_idx, rg.continent_id));
                next_reg_idx += 1;
            }
        }
        let max_pl = db.places.next_id() as usize + 1;
        let mut place_region = vec![None; max_pl];
        for (pl_id, pl) in db.places.iter() {
            let Some(rid) = pl.region_id.as_deref() else {
                continue;
            };
            let entry = if let Some(&found) = reg_map.get(rid) {
                found
            } else {
                let pair = (next_reg_idx, None);
                reg_map.insert(rid, pair);
                next_reg_idx += 1;
                pair
            };
            let r_num = entry
                .1
                .or_else(|| rid.strip_prefix('r').and_then(|d| d.parse::<i64>().ok()));
            let idx = pl_id.as_u32() as usize;
            if idx >= place_region.len() {
                place_region.resize(idx + 1, None);
            }
            place_region[idx] = Some((entry.0, r_num));
        }

        let mut cache = Self {
            persisted_claims,
            place_region,
            war_enemies_by_sect: OrdMap::new(),
        };
        cache.rebuild_war_enemies(war_pairs);
        cache
    }

    pub(crate) fn rebuild_war_enemies(&mut self, war_pairs: &[(String, String)]) {
        self.war_enemies_by_sect.clear();
        for (a, b) in war_pairs {
            if let Some(list) = self.war_enemies_by_sect.get_mut(a.as_str()) {
                list.push(b.clone());
            } else {
                self.war_enemies_by_sect.insert(a.clone(), vec![b.clone()]);
            }
            if let Some(list) = self.war_enemies_by_sect.get_mut(b.as_str()) {
                list.push(a.clone());
            } else {
                self.war_enemies_by_sect.insert(b.clone(), vec![a.clone()]);
            }
        }
    }

    pub(crate) fn is_persisted_claimed(&self, pid: PersonId, allow_ref: &str) -> bool {
        self.persisted_claims
            .get(&pid)
            .is_some_and(|owner_ref| owner_ref != allow_ref)
    }

    pub(crate) fn note_claim(&mut self, pid: PersonId, ref_id: &str) {
        self.persisted_claims.insert(pid, ref_id.to_owned());
    }

    pub(crate) fn place_region_info(&self, loc: Option<&str>) -> Option<(u32, Option<i64>)> {
        let pl = crate::data_cache::parse_place_id_any(loc?)?;
        self.place_region
            .get(pl.as_u32() as usize)
            .copied()
            .flatten()
    }

    pub(crate) fn war_enemies_of(&self, sect_id: &str) -> &[String] {
        self.war_enemies_by_sect
            .get(sect_id)
            .map_or(&[], Vec::as_slice)
    }
}
