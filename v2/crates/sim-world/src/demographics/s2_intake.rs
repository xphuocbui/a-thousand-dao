//! Fast demographic intake & births for `S2_people` keeping world population near target (`5,000`).
//!
//! Avoids quadratic `children_of` scans by indexing living parent candidates in a single pass.

use serde_json::json;
use sim_core::{GodotPcg32, IdKey, PersonId, PlaceId, SectId, gmath};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::linh_can::DEFAULT_ELEMENT_CYCLE;
use sim_state::{Holder, WorldDb};

use crate::demographics::admission::{AdmissionConfig, admits_outer};
use crate::demographics::s2_people::fast_parse_person_id;
use crate::ties::families::{ChildrenIndex, Families};

/// Target living cultivator population mirroring v1 `world_generation.json`.
pub const TARGET_LIVING_CULTIVATORS: usize = 5_000;
/// Cap on births/replacements spawned in a single season (keeps tick latency low).
pub const MAX_INTAKE_PER_SEASON: usize = 48;
/// Default share of new cultivators born as children of existing living cultivators.
pub const DEFAULT_BIRTH_SHARE: f64 = 0.30;
/// Maximum living children per parent matching `world_generation.json:families.children_max`.
const CHILDREN_MAX: usize = 3;
/// Default parent-child minimum age gap matching `world_generation.json:families.parent_age_gap`.
const DEFAULT_PARENT_AGE_GAP: f64 = 18.0;

/// Canonical 24 two-syllable Hán-Việt compound surnames (`v1:DaoLineages::COMPOUND_SURNAMES`).
const COMPOUND_SURNAMES: [&str; 24] = [
    "Công Tôn",
    "Thượng Quan",
    "Tư Không",
    "Độc Cô",
    "Âu Dương",
    "Nam Cung",
    "Gia Cát",
    "Đông Phương",
    "Tây Môn",
    "Mộ Dung",
    "Hoàng Phủ",
    "Hạ Hầu",
    "Lệnh Hồ",
    "Vũ Văn",
    "Trưởng Tôn",
    "Bách Lý",
    "Đoan Mộc",
    "Tư Mã",
    "Tư Đồ",
    "Huyền Minh",
    "Bắc Minh",
    "Đông Quách",
    "Hiên Viên",
    "Uất Trì",
];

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

/// Summary of one cultivator spawned by `S2_people` intake.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IntakeSpawned {
    pub person_id: PersonId,
    pub sect_id: Option<SectId>,
    pub location_id: Option<String>,
    pub is_birth: bool,
}

fn surname_of(name: &str) -> &str {
    let trimmed = name.trim();
    if trimmed.is_empty() {
        return "";
    }
    let mut best = "";
    for cs in COMPOUND_SURNAMES {
        if trimmed.len() > cs.len()
            && trimmed.starts_with(cs)
            && trimmed.as_bytes().get(cs.len()) == Some(&b' ')
            && cs.len() > best.len()
        {
            best = cs;
        }
    }
    if !best.is_empty() {
        best
    } else {
        trimmed.split_whitespace().next().unwrap_or("")
    }
}

fn bias_element_for_place(db: &WorldDb, place_id: Option<&str>) -> Option<&'static str> {
    let pid_s = place_id.filter(|s| !s.is_empty())?;
    let pl_id = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", pid_s)?;
    let pl = db.places.get(pl_id)?;
    let hint = pl
        .site
        .as_ref()
        .and_then(|s| s.get("resource"))
        .and_then(serde_json::Value::as_str)
        .or_else(|| {
            pl.province_id
                .as_deref()
                .and_then(|v| sim_state::parse_prefixed_id::<sim_core::ProvinceId>("v", v))
                .and_then(|vid| db.provinces.get(vid))
                .and_then(|pr| pr.main_good.as_ref()?.as_str())
        })
        .unwrap_or("")
        .to_ascii_lowercase();
    if hint.contains("ore") || hint.contains("metal") || hint.contains("kim") {
        Some("kim")
    } else if hint.contains("herb") || hint.contains("wood") || hint.contains("moc") {
        Some("moc")
    } else if hint.contains("water") || hint.contains("lake") || hint.contains("thuy") {
        Some("thuy")
    } else if hint.contains("fire") || hint.contains("lava") || hint.contains("hoa") {
        Some("hoa")
    } else if hint.contains("earth") || hint.contains("stone") || hint.contains("tho") {
        Some("tho")
    } else {
        None
    }
}

/// Computes Formula F2 sect seat capacity: `floor(cap_base * max(0.1, capacity_mult) * (1 + i * I) + 1e-6)`
/// where `I` is effective `"institutions"` level for great sects and `levels["institutions"]` for minor sects
/// (`RC6-03-P1-31`, `sect_economy.gd:296-304`).
#[must_use]
pub fn sect_effective_capacity(
    eco: &crate::sects::economy::SectEconomyConfig,
    db: &WorldDb,
    sid: SectId,
    s: &sim_data::SectRecord,
) -> f64 {
    let is_great = s.kind.as_deref() == Some("great");
    let base = if is_great {
        eco.cap_base_great as f64
    } else {
        eco.cap_base_minor as f64
    };
    let mult = s.capacity_mult.unwrap_or(1.0).max(0.1);
    let i_lv = if is_great {
        crate::sects::economy::effective_level(eco, db, sid, "institutions")
    } else {
        f64::from(crate::sects::economy::level_field_of(s, "institutions"))
    };
    gmath::floor(base * mult * (1.0 + eco.intake_i * i_lv) + 1e-6).max(0.0)
}

fn living_sect_member_count(db: &WorldDb, sid: SectId) -> usize {
    db.by_sect(sid)
        .iter()
        .filter(|&&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_beast))
        .count()
}

fn roll_intake_linh_can(
    gd_opt: Option<&GameData>,
    bias_el: Option<&str>,
    srng: &mut GodotPcg32,
) -> serde_json::Value {
    let base_pool: Vec<&str> = gd_opt
        .filter(|gd| !gd.character_elements.cycle.is_empty())
        .map_or_else(
            || DEFAULT_ELEMENT_CYCLE.to_vec(),
            |gd| {
                gd.character_elements
                    .cycle
                    .iter()
                    .map(String::as_str)
                    .collect()
            },
        );
    let mut pool = base_pool.clone();
    if let Some(b) = bias_el
        && pool.contains(&b)
    {
        pool.push(b);
    }
    let r = f64::from(srng.randf());
    let n_els = if base_pool.len() >= 3 && r >= 0.72 {
        3
    } else if base_pool.len() >= 2 && r >= 0.30 {
        2
    } else {
        1
    };
    let mut els = serde_json::Map::new();
    let mut picked: Vec<&str> = Vec::with_capacity(n_els);
    let max_tries = pool.len().saturating_mul(2).max(4);
    for _ in 0..max_tries {
        if picked.len() >= n_els {
            break;
        }
        let el = pool[srng.rand_bounded(pool.len() as u32) as usize];
        if !picked.contains(&el) {
            picked.push(el);
            let base = match n_els {
                1 => 58.0 + f64::from(srng.randf()) * 37.0,
                2 => 40.0 + f64::from(srng.randf()) * 42.0,
                _ => 28.0 + f64::from(srng.randf()) * 38.0,
            };
            els.insert(el.to_owned(), json!(gmath::round(base * 10.0) / 10.0));
        }
    }
    if els.is_empty() {
        let fallback = pool.first().copied().unwrap_or("kim");
        els.insert(fallback.to_owned(), json!(50.0));
    }
    json!({"elements": els, "variants": {}, "road": {}})
}

/// Request context for [`spawn_intake_cultivators_with_gd`].
#[derive(Debug, Clone, Copy)]
pub struct IntakeSpawnCtx<'a> {
    pub gd: Option<&'a GameData>,
    pub count: usize,
    pub eligible_parents: &'a [PersonId],
    pub year: i32,
    pub season: u32,
    pub game_seed: u64,
    pub abs_season: i64,
}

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
    spawn_intake_cultivators_with_gd(
        db,
        &IntakeSpawnCtx {
            gd: None,
            count,
            eligible_parents,
            year,
            season,
            game_seed,
            abs_season,
        },
    )
    .into_iter()
    .filter(|s| s.is_birth)
    .count()
}

/// Spawns `count` new young cultivators using [`GameData`] admission/family config when supplied.
///
/// Returns every spawned cultivator so `S2_people` can update realm, sect, and spatial tallies.
pub fn spawn_intake_cultivators_with_gd(
    db: &mut WorldDb,
    ctx: &IntakeSpawnCtx<'_>,
) -> Vec<IntakeSpawned> {
    let (gd_opt, count, eligible_parents, year, season, game_seed, abs_season) = (
        ctx.gd,
        ctx.count,
        ctx.eligible_parents,
        ctx.year,
        ctx.season,
        ctx.game_seed,
        ctx.abs_season,
    );
    if count == 0 {
        return Vec::new();
    }
    let eco = gd_opt.map_or_else(
        crate::sects::economy::sect_economy_config_current,
        crate::sects::economy::sect_economy_config_for,
    );
    let active_sects: Vec<(SectId, Option<String>)> = db
        .sects
        .iter()
        .filter(|&(sid, s)| {
            s.status.as_deref().unwrap_or("active") == "active"
                && !matches!(s.state.as_deref(), Some("strained" | "collapsing"))
                && (living_sect_member_count(db, sid) as f64)
                    < sect_effective_capacity(&eco, db, sid, s)
        })
        .map(|(sid, s)| (sid, s.hq_place_id.clone()))
        .collect();
    let place_ids: Vec<PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    let adm_cfg = gd_opt.map_or_else(AdmissionConfig::default, AdmissionConfig::from_game_data);
    let fam_cfg = gd_opt.and_then(|gd| gd.world_generation.sections.get("families"));
    let children_max = fam_cfg
        .and_then(|f| f.get("children_max"))
        .and_then(DataVal::as_i64)
        .map_or(CHILDREN_MAX, |v| v.max(1) as usize);
    let parent_age_gap = fam_cfg
        .and_then(|f| f.get("parent_age_gap"))
        .and_then(DataVal::as_f64)
        .unwrap_or(DEFAULT_PARENT_AGE_GAP)
        .max(0.0);
    let birth_share = fam_cfg
        .and_then(|f| f.get("birth_share"))
        .and_then(DataVal::as_f64)
        .unwrap_or(DEFAULT_BIRTH_SHARE)
        .clamp(0.0, 1.0);
    // Primary `parent_id` only (`v1:families.gd:320-322, 742, 770`): `co_parent_id` never counts
    // against `children_max`.
    let mut child_counts = vec![0usize; db.people.next_id() as usize + 1];
    for &lid in db.living() {
        let Some(p) = db.people.get(lid) else {
            continue;
        };
        if let Some(pid) = p.parent_id.as_deref().and_then(fast_parse_person_id) {
            let idx = pid.get() as usize;
            if idx < child_counts.len() {
                child_counts[idx] += 1;
            }
        }
    }
    let open_parents: Vec<PersonId> = eligible_parents
        .iter()
        .copied()
        .filter(|pid| child_counts.get(pid.get() as usize).copied().unwrap_or(0) < children_max)
        .collect();
    let mut children_idx: Option<ChildrenIndex> = None;
    let mut srng = GodotPcg32::keyed_str(&format!("s2_intake:{game_seed}:{abs_season}"));
    let mut spawned = Vec::with_capacity(count);

    for i in 0..count {
        let Some(pid) = PersonId::from_u32(db.alloc_id("people")) else {
            continue;
        };
        let parent_opt = if !open_parents.is_empty() && f64::from(srng.randf()) < birth_share {
            let idx = srng.rand_bounded(open_parents.len() as u32) as usize;
            let cand = open_parents[idx];
            if child_counts.get(cand.get() as usize).copied().unwrap_or(0) < children_max {
                Some(cand)
            } else {
                None
            }
        } else {
            None
        };
        let age = if parent_opt.is_some() {
            16.0
        } else {
            16.0 + f64::from(srng.rand_bounded(7))
        };

        let (parent_id_s, co_parent_id_s, family_id_s, parent_sect, parent_loc, parent_surname) =
            if let Some(par_id) = parent_opt
                && let Some(par) = db.people.get(par_id)
            {
                let fam = par
                    .family_id
                    .clone()
                    .unwrap_or_else(|| format!("fam_{par_id}"));
                let min_co_age = age + parent_age_gap;
                let co = par.spouse_id.clone().filter(|cs| {
                    fast_parse_person_id(cs)
                        .and_then(|cid| db.people.get(cid))
                        .is_some_and(|cp| cp.alive && !cp.is_beast && cp.age >= min_co_age)
                });
                let surname = surname_of(&par.name).to_owned();
                let ps = par.parsed_sect_id().filter(|&sid| {
                    db.sects.get(sid).is_some_and(|s| {
                        s.status.as_deref().unwrap_or("active") == "active"
                            && !matches!(s.state.as_deref(), Some("strained" | "collapsing"))
                            && (living_sect_member_count(db, sid) as f64)
                                < sect_effective_capacity(&eco, db, sid, s)
                    })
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

        let bias_el = bias_element_for_place(db, parent_loc.as_deref());
        let linh_can_val = roll_intake_linh_can(gd_opt, bias_el, &mut srng);
        let probe_person = PersonRecord {
            linh_can: Some(linh_can_val.clone()),
            ..PersonRecord::default()
        };
        let (sect_opt, loc_opt) = if let Some(psid) = parent_sect
            && db
                .sects
                .get(psid)
                .is_some_and(|s| admits_outer(&adm_cfg, s, &probe_person))
        {
            let hq = db.sects.get(psid).and_then(|s| s.hq_place_id.clone());
            (Some(psid.to_string()), hq.or(parent_loc))
        } else if !active_sects.is_empty() && (i % 4) != 3 {
            let start = srng.rand_bounded(active_sects.len() as u32) as usize;
            let picked = (0..active_sects.len()).find_map(|off| {
                let (sid, hq) = &active_sects[(start + off) % active_sects.len()];
                db.sects.get(*sid).and_then(|s| {
                    let has_room = (living_sect_member_count(db, *sid) as f64)
                        < sect_effective_capacity(&eco, db, *sid, s);
                    (has_room && admits_outer(&adm_cfg, s, &probe_person))
                        .then(|| (sid.to_string(), hq.clone()))
                })
            });
            if let Some((sid_s, hq)) = picked {
                (Some(sid_s), hq.or(parent_loc))
            } else if let Some(ploc) = parent_loc {
                (None, Some(ploc))
            } else if !place_ids.is_empty() {
                (
                    None,
                    Some(place_ids[srng.rand_bounded(place_ids.len() as u32) as usize].to_string()),
                )
            } else {
                (None, None)
            }
        } else if let Some(ploc) = parent_loc {
            (None, Some(ploc))
        } else if !place_ids.is_empty() {
            (
                None,
                Some(place_ids[srng.rand_bounded(place_ids.len() as u32) as usize].to_string()),
            )
        } else {
            (None, None)
        };

        let is_birth = parent_id_s.is_some();
        let mem_kind = if is_birth {
            "born_into_dao"
        } else {
            "entered_dao"
        };
        let created_by = if is_birth { "birth" } else { "intake" };
        let memories = vec![json!({"yr": year, "s": season, "kind": mem_kind})];
        let sect_rank = sect_opt.as_ref().map(|_| "ngoai_mon".to_owned());
        let joined_sect = sect_opt.as_deref().and_then(|s| s.parse::<SectId>().ok());
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("{sn} {ga} {gb}"),
                alive: true,
                gender: Some(
                    if (i + srng.rand_bounded(2) as usize).is_multiple_of(2) {
                        "male"
                    } else {
                        "female"
                    }
                    .to_owned(),
                ),
                age,
                born_year: Some(i64::from(year) - (age as i64)),
                level: 1,
                level_peak: 1,
                sect_id: sect_opt,
                sect_rank,
                location_id: loc_opt.clone(),
                home_id: loc_opt.clone(),
                parent_id: parent_id_s.clone(),
                co_parent_id: co_parent_id_s.clone(),
                family_id: family_id_s,
                created_by: Some(created_by.to_owned()),
                power: Some(100.0),
                vitality: 1.0,
                linh_can: Some(linh_can_val),
                memories,
                ..PersonRecord::default()
            },
        );
        if let Some(jsid) = joined_sect
            && let Some(sect) = db.sects.get_mut(jsid)
        {
            let pid_s = pid.to_string();
            if !sect.members.contains(&pid_s) {
                sect.members.push(pid_s);
            }
        }
        db.ledger.seed_balance(&Holder::Npc(pid), 0.0);

        if let Some(par_id) = parent_opt
            && is_birth
        {
            let cidx = children_idx.get_or_insert_with(|| ChildrenIndex::from_all_people(db));
            Families::link_with_index(db, pid, par_id, abs_season, cidx);
            crate::demographics::s2_bt_helpers::enroll_child_blood_lineage(db, par_id, pid);
            cidx.push_child(par_id, pid);
            if let Some(cp_id) = db
                .people
                .get(pid)
                .and_then(|p| p.co_parent_id.as_deref())
                .and_then(fast_parse_person_id)
            {
                cidx.push_child(cp_id, pid);
            }
            let pidx = par_id.get() as usize;
            if pidx >= child_counts.len() {
                child_counts.resize(pidx + 1, 0);
            }
            child_counts[pidx] += 1;
        }
        spawned.push(IntakeSpawned {
            person_id: pid,
            sect_id: joined_sect,
            location_id: loc_opt,
            is_birth,
        });
    }
    spawned
}
