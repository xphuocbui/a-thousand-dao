//! Fast demographic intake & births for `S2_people` keeping world population near target (`5,000`).
//!
//! Avoids quadratic `children_of` scans by indexing living parent candidates in a single pass.

use serde_json::json;
use sim_core::{GodotPcg32, PersonId, SectId};
use sim_data::PersonRecord;
use sim_state::{Holder, WorldDb};

use crate::ties::ties_pin;

/// Target living cultivator population mirroring v1 `world_generation.json`.
pub const TARGET_LIVING_CULTIVATORS: usize = 5_000;
/// Cap on births/replacements spawned in a single season (keeps tick latency low).
pub const MAX_INTAKE_PER_SEASON: usize = 48;
/// Default share of new cultivators born as children of existing living cultivators.
pub const DEFAULT_BIRTH_SHARE: f64 = 0.35;

const REPL_SURNAMES: [&str; 12] = [
    "Lâm", "Trần", "Lý", "Nguyễn", "Vương", "Trương", "Liễu", "Tô", "Diệp", "Hàn", "Cố", "Bạch",
];
const REPL_GIVEN_A: [&str; 12] = [
    "Thanh", "Huyền", "Ngọc", "Vân", "Minh", "Lăng", "Tuyết", "Phong", "Tinh", "Nguyệt", "Đạo",
    "Linh",
];
const REPL_GIVEN_B: [&str; 12] = [
    "Tâm", "Trần", "Vũ", "Sơn", "Hải", "Dao", "Hành", "Dật", "Nhi", "Linh", "Tùng", "Kỳ",
];
const REPL_ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];

/// Spawns `count` new young cultivators (`age 16..22`), linking `birth_share` of them as
/// children of eligible living cultivators (with `parent_id`, `co_parent_id`, `family_id`, and `kin` ties).
///
/// Returns the number of births with linked parents.
pub fn spawn_intake_cultivators(
    db: &mut WorldDb,
    count: usize,
    eligible_parents: &[PersonId],
    year: i32,
    season: u32,
    game_seed: u64,
    abs_season: i64,
) -> usize {
    if count == 0 {
        return 0;
    }
    let active_sects: Vec<(SectId, Option<String>)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(sid, s)| (sid, s.hq_place_id.clone()))
        .collect();
    let place_ids: Vec<String> = db
        .places
        .iter()
        .take(128)
        .map(|(_, p)| p.id.clone())
        .collect();
    let mut srng = GodotPcg32::keyed_str(&format!("s2_intake:{game_seed}:{abs_season}"));
    let mut linked_births = 0usize;

    for i in 0..count {
        let Some(pid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let parent_opt =
            if !eligible_parents.is_empty() && f64::from(srng.randf()) < DEFAULT_BIRTH_SHARE {
                let idx = srng.rand_bounded(eligible_parents.len() as u32) as usize;
                Some(eligible_parents[idx])
            } else {
                None
            };

        let (parent_id_s, co_parent_id_s, family_id_s, parent_sect, parent_loc, parent_surname) =
            if let Some(par_id) = parent_opt
                && let Some(par) = db.people.get(par_id)
            {
                let fam = par
                    .family_id
                    .clone()
                    .unwrap_or_else(|| format!("fam_{par_id}"));
                let co = par.spouse_id.clone();
                let surname = par.name.split_whitespace().next().unwrap_or("").to_owned();
                let ps = par.parsed_sect_id().filter(|&sid| {
                    db.sects
                        .get(sid)
                        .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
                });
                (
                    Some(par_id.to_string()),
                    co,
                    Some(fam),
                    ps,
                    par.location_id.clone(),
                    (!surname.is_empty()).then_some(surname),
                )
            } else {
                (None, None, None, None, None, None)
            };

        let sn = parent_surname.as_deref().unwrap_or_else(|| {
            REPL_SURNAMES[srng.rand_bounded(REPL_SURNAMES.len() as u32) as usize]
        });
        let ga = REPL_GIVEN_A[srng.rand_bounded(REPL_GIVEN_A.len() as u32) as usize];
        let gb = REPL_GIVEN_B[srng.rand_bounded(REPL_GIVEN_B.len() as u32) as usize];
        let el = REPL_ELEMENTS[srng.rand_bounded(REPL_ELEMENTS.len() as u32) as usize];
        let age = if parent_id_s.is_some() {
            16.0
        } else {
            16.0 + f64::from(srng.rand_bounded(7))
        };

        let (sect_opt, loc_opt) = if let Some(psid) = parent_sect {
            let hq = db.sects.get(psid).and_then(|s| s.hq_place_id.clone());
            (Some(psid.to_string()), hq.or(parent_loc))
        } else if !active_sects.is_empty() && (i % 4) != 3 {
            let (sid, hq) = &active_sects[srng.rand_bounded(active_sects.len() as u32) as usize];
            (Some(sid.to_string()), hq.clone().or(parent_loc))
        } else if let Some(ploc) = parent_loc {
            (None, Some(ploc))
        } else if !place_ids.is_empty() {
            (
                None,
                Some(place_ids[srng.rand_bounded(place_ids.len() as u32) as usize].clone()),
            )
        } else {
            (None, None)
        };

        let mut els = serde_json::Map::new();
        els.insert(el.to_owned(), json!(50.0));
        let mem_kind = if parent_id_s.is_some() {
            "born_into_dao"
        } else {
            "entered_dao"
        };
        let memories = vec![json!({"yr": year, "s": season, "kind": mem_kind})];
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("{sn} {ga} {gb}"),
                alive: true,
                gender: Some(
                    if (i + srng.rand_bounded(2) as usize).is_multiple_of(2) {
                        "M"
                    } else {
                        "F"
                    }
                    .to_owned(),
                ),
                age,
                born_year: Some(i64::from(year) - (age as i64)),
                level: 1,
                level_peak: 1,
                sect_id: sect_opt,
                sect_rank: Some("ngoai_mon".to_owned()),
                location_id: loc_opt.clone(),
                home_id: loc_opt,
                parent_id: parent_id_s.clone(),
                co_parent_id: co_parent_id_s.clone(),
                family_id: family_id_s,
                created_by: Some("worldgen".to_owned()),
                power: Some(15.0),
                vitality: 1.0,
                linh_can: Some(json!({"elements": els, "variants": {}, "road": {}})),
                memories,
                ..PersonRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Npc(pid), 0.0);

        if let Some(par_id) = parent_opt
            && parent_id_s.is_some()
        {
            let _ = ties_pin::add_pinned(db, par_id, pid, "kin", abs_season);
            if let Some(co_id) = co_parent_id_s
                .as_deref()
                .and_then(|s| s.parse::<PersonId>().ok())
                .filter(|&cid| cid != pid && cid != par_id)
                && db.people.get(co_id).is_some_and(|p| p.alive)
            {
                let _ = ties_pin::add_pinned(db, co_id, pid, "kin", abs_season);
            }
            linked_births += 1;
        }
    }
    linked_births
}
