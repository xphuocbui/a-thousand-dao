//! Deterministic Y1200 `DaoLineages` bootstrap (`RC16-5B-13`, `IC-W16-M2-07`,
//! oracle `dao_lineages.gd:786-965`, `world_builder.gd:110`).
//!
//! Seeds major cast Bloodlines (*Huyết Mạch*) and Master-Disciple (*Sư Môn*) lineages from
//! existing `people` (`parent_id`, `co_parent_id`, `master_id`) and `ties` (`pin.su_do`).
//! Idempotent and consumes zero `session.rng` draws.

use std::collections::BTreeMap;

use serde_json::{Map, Value, json};
use sim_core::{
    GodotPcg32, IdKey, OrdMap, PersonId, ProvinceId, SectId, SimError, SimResult, TieId,
};
use sim_data::{DataVal, GameData, PersonRecord, TieRecord};
use sim_state::WorldDb;
use sim_story::agency::dao_lineages::{
    KIND_BLOOD, KIND_SU_MON, MAX_LINEAGES, RegisterLineageReq, enroll_member, ensure_store,
    register_lineage,
};

const BOOTSTRAP_MAX_BLOOD: usize = 44;
const BOOTSTRAP_MAX_SU_MON: usize = 44;

fn initial_renown_points(founder: &PersonRecord, follower_count: usize) -> f64 {
    let r = founder.realm_index.clamp(0, 4) as f64;
    let mut pts = r * 35.0 + (follower_count as f64) * 8.0;
    if founder.sect_rank.as_deref() == Some("tong_chu") {
        pts += 40.0;
    }
    if founder
        .cast_key
        .as_deref()
        .is_some_and(|s| !s.trim().is_empty())
    {
        pts += 20.0;
    }
    pts
}

fn push_unique_pid(map: &mut BTreeMap<String, Vec<String>>, key: String, val: String) {
    let list = map.entry(key).or_default();
    if !list.iter().any(|x| x == &val) {
        list.push(val);
    }
}

/// Deterministic Y1200 bootstrap of initial Blood and Master-Disciple lineages into
/// `w_world_ledgers["dao_lineages"]` and typed `PersonRecord.{dao_lineage_id, su_mon_lineage_id}`.
pub(crate) fn bootstrap_initial_lineages(db: &mut WorldDb, start_year: i32) {
    if db.people.is_empty() {
        return;
    }
    let mut children_by_parent: BTreeMap<String, Vec<String>> = BTreeMap::new();
    let mut disciples_by_master: BTreeMap<String, Vec<String>> = BTreeMap::new();
    let mut people_ids: Vec<(String, PersonId)> = db
        .people
        .iter()
        .map(|(pid, _)| (pid.to_string(), pid))
        .collect();
    people_ids.sort_by(|a, b| a.0.cmp(&b.0));

    let has_person = |id_s: &str| {
        id_s.parse::<PersonId>()
            .ok()
            .is_some_and(|id| db.people.get(id).is_some())
    };
    for (pid_s, pid) in &people_ids {
        let Some(p) = db.people.get(*pid) else {
            continue;
        };
        if p.is_beast {
            continue;
        }
        for par_opt in [p.parent_id.as_deref(), p.co_parent_id.as_deref()] {
            if let Some(par) = par_opt.map(str::trim).filter(|s| !s.is_empty())
                && par != pid_s
                && has_person(par)
            {
                push_unique_pid(&mut children_by_parent, par.to_owned(), pid_s.clone());
            }
        }
        if let Some(mid) = p
            .master_id
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            && mid != pid_s
            && has_person(mid)
        {
            push_unique_pid(&mut disciples_by_master, mid.to_owned(), pid_s.clone());
        }
    }
    // Harvest `pin.su_do` and `pin.kin` ties in canonical sorted tie-ID order.
    let mut tie_ids: Vec<(String, sim_core::TieId)> = db
        .ties
        .iter()
        .map(|(tid, _)| (tid.to_string(), tid))
        .collect();
    tie_ids.sort_by(|a, b| a.0.cmp(&b.0));
    for (_, tid) in tie_ids {
        let Some(t) = db.ties.get(tid) else {
            continue;
        };
        let Some(pin_obj) = t.pin.as_ref().and_then(Value::as_object) else {
            continue;
        };
        let a_s = t.a.trim();
        let b_s = t.b.trim();
        if let Some(sd_master) = pin_obj
            .get("su_do")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            && has_person(sd_master)
        {
            let disc = if a_s == sd_master {
                b_s
            } else if b_s == sd_master {
                a_s
            } else {
                ""
            };
            if !disc.is_empty() && has_person(disc) {
                push_unique_pid(
                    &mut disciples_by_master,
                    sd_master.to_owned(),
                    disc.to_owned(),
                );
            }
        }
        if pin_obj.contains_key("kin")
            && !a_s.is_empty()
            && !b_s.is_empty()
            && a_s != b_s
            && let (Ok(aid), Ok(bid)) = (a_s.parse::<PersonId>(), b_s.parse::<PersonId>())
            && let (Some(pa), Some(pb)) = (db.people.get(aid), db.people.get(bid))
            && !pa.is_beast
            && !pb.is_beast
        {
            let age_a = pa.age;
            let age_b = pb.age;
            if age_a - age_b >= 15.0 {
                push_unique_pid(&mut children_by_parent, a_s.to_owned(), b_s.to_owned());
            } else if age_b - age_a >= 15.0 {
                push_unique_pid(&mut children_by_parent, b_s.to_owned(), a_s.to_owned());
            } else if pa.realm_index != pb.realm_index {
                let (par, child) = if pa.realm_index > pb.realm_index {
                    (a_s, b_s)
                } else {
                    (b_s, a_s)
                };
                push_unique_pid(&mut children_by_parent, par.to_owned(), child.to_owned());
            } else {
                let (par, child) = if a_s < b_s { (a_s, b_s) } else { (b_s, a_s) };
                push_unique_pid(&mut children_by_parent, par.to_owned(), child.to_owned());
            }
        }
    }

    // 1. Bloodline founders (root ancestors with descendants).
    let mut blood_cands: Vec<(i64, String, Vec<String>)> = Vec::new();
    for (par_s, kids) in &children_by_parent {
        let Ok(par_pid) = par_s.parse::<PersonId>() else {
            continue;
        };
        let Some(par) = db.people.get(par_pid) else {
            continue;
        };
        if par.is_beast {
            continue;
        }
        let own_par = par.parent_id.as_deref().map(str::trim).unwrap_or("");
        if !own_par.is_empty() && children_by_parent.contains_key(own_par) {
            continue;
        }
        let is_cast = par
            .cast_key
            .as_deref()
            .is_some_and(|s| !s.trim().is_empty());
        if !is_cast && par.realm_index < 2 && kids.len() < 2 {
            continue;
        }
        let score = par.realm_index * 100 + if is_cast { 80 } else { 0 } + (kids.len() as i64) * 25;
        blood_cands.push((score, par_s.clone(), kids.clone()));
    }
    blood_cands.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));

    let mut blood_added = 0usize;
    for (_, fid_s, mut kids) in blood_cands {
        let cur_len = ensure_store(db).map_or(MAX_LINEAGES, |m| m.len());
        if blood_added >= BOOTSTRAP_MAX_BLOOD || cur_len >= MAX_LINEAGES {
            break;
        }
        let lin_id = format!("lin_{KIND_BLOOD}_{fid_s}");
        if ensure_store(db).is_some_and(|m| m.contains_key(&lin_id)) {
            continue;
        }
        let Ok(fid) = fid_s.parse::<PersonId>() else {
            continue;
        };
        let Some((sect_s, init_pts)) = db.people.get(fid).map(|f| {
            (
                f.sect_id.clone().unwrap_or_default(),
                initial_renown_points(f, kids.len()),
            )
        }) else {
            continue;
        };
        let Some(created) = register_lineage(
            db,
            &RegisterLineageReq {
                founder_id: fid,
                kind: KIND_BLOOD,
                lineage_name: "",
                founded_year: start_year,
                sect_id: &sect_s,
                initial_points: init_pts,
                emit_event: false,
                season: 0,
            },
        ) else {
            continue;
        };
        let cid = created
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if cid.is_empty() {
            continue;
        }
        kids.sort();
        for kid_s in kids {
            if let Ok(kpid) = kid_s.parse::<PersonId>() {
                let _ = enroll_member(db, &cid, kpid);
            }
            if let Some(gkids) = children_by_parent.get(&kid_s) {
                let mut gsorted = gkids.clone();
                gsorted.sort();
                for gk_s in gsorted {
                    if let Ok(gkpid) = gk_s.parse::<PersonId>() {
                        let _ = enroll_member(db, &cid, gkpid);
                    }
                }
            }
        }
        blood_added += 1;
    }

    // 2. Su Mon (Master-Disciple) founders.
    let mut sumon_cands: Vec<(i64, String, Vec<String>)> = Vec::new();
    for (mid_s, discs) in &disciples_by_master {
        let Ok(mid_pid) = mid_s.parse::<PersonId>() else {
            continue;
        };
        let Some(mrec) = db.people.get(mid_pid) else {
            continue;
        };
        if mrec.is_beast {
            continue;
        }
        let is_cast = mrec
            .cast_key
            .as_deref()
            .is_some_and(|s| !s.trim().is_empty());
        let is_elder = mrec
            .sect_rank
            .as_deref()
            .map(|r| r.trim().to_ascii_lowercase())
            .is_some_and(|r| {
                matches!(
                    r.as_str(),
                    "tong_chu" | "thai_thuong" | "truong_lao" | "retired_head"
                )
            });
        if !is_cast && !is_elder && mrec.realm_index < 2 {
            continue;
        }
        let score = mrec.realm_index * 100
            + if is_elder { 90 } else { 0 }
            + if is_cast { 60 } else { 0 }
            + (discs.len() as i64) * 20;
        sumon_cands.push((score, mid_s.clone(), discs.clone()));
    }
    sumon_cands.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));

    let mut sumon_added = 0usize;
    for (_, mid_s, mut discs) in sumon_cands {
        let cur_len = ensure_store(db).map_or(MAX_LINEAGES, |m| m.len());
        if sumon_added >= BOOTSTRAP_MAX_SU_MON || cur_len >= MAX_LINEAGES {
            break;
        }
        let lin_id = format!("lin_{KIND_SU_MON}_{mid_s}");
        if ensure_store(db).is_some_and(|m| m.contains_key(&lin_id)) {
            continue;
        }
        let Ok(mid) = mid_s.parse::<PersonId>() else {
            continue;
        };
        let Some((sect_s, init_pts)) = db.people.get(mid).map(|f| {
            (
                f.sect_id.clone().unwrap_or_default(),
                initial_renown_points(f, discs.len()),
            )
        }) else {
            continue;
        };
        let Some(created) = register_lineage(
            db,
            &RegisterLineageReq {
                founder_id: mid,
                kind: KIND_SU_MON,
                lineage_name: "",
                founded_year: start_year,
                sect_id: &sect_s,
                initial_points: init_pts,
                emit_event: false,
                season: 0,
            },
        ) else {
            continue;
        };
        let cid = created
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if cid.is_empty() {
            continue;
        }
        discs.sort();
        for did_s in discs {
            if let Ok(dpid) = did_s.parse::<PersonId>() {
                let _ = enroll_member(db, &cid, dpid);
            }
        }
        sumon_added += 1;
    }
}

const ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];

/// Seeds all 16 authored historical sect grudges & counter-coalition pacts (`RC16-5B-13`,
/// oracle `world_builder.gd:92` -> `sect_politics.gd:443-462`).
pub(crate) fn seed_historical_grudges(
    gd: &GameData,
    db: &mut WorldDb,
    sect_key_to_id: &OrdMap<String, SectId>,
) {
    for g in &gd.world_history.territory.grudges {
        let Some(pair) = g.get("pair").and_then(DataVal::as_list) else {
            continue;
        };
        if pair.len() < 2 {
            continue;
        }
        let (Some(ak), Some(bk)) = (pair[0].as_str(), pair[1].as_str()) else {
            continue;
        };
        let (Some(&sid_a), Some(&sid_b)) = (
            sect_key_to_id.get(&ak.to_owned()),
            sect_key_to_id.get(&bk.to_owned()),
        ) else {
            continue;
        };
        let active = |id: SectId| {
            db.sects
                .get(id)
                .is_some_and(|s| s.status.as_deref() == Some("active"))
        };
        if !active(sid_a) || !active(sid_b) {
            continue;
        }
        let kind = g
            .get("kind")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .trim()
            .to_ascii_lowercase();
        let (a_s, b_s) = (sid_a.to_string(), sid_b.to_string());
        if kind == "pact" || kind == "counter_coalition" {
            for (src, dst) in [(sid_a, &b_s), (sid_b, &a_s)] {
                if let Some(s) = db.sects.get_mut(src) {
                    let mut rels = s
                        .relation
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    rels.insert(dst.clone(), Value::String("pact".to_owned()));
                    s.relation = Some(Value::Object(rels));
                }
            }
        } else {
            let val = g.get("g").and_then(DataVal::as_f64).unwrap_or(0.0);
            for (src, dst) in [(sid_a, &b_s), (sid_b, &a_s)] {
                if let Some(s) = db.sects.get_mut(src) {
                    let mut gr = s
                        .grudge
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    gr.insert(dst.clone(), json!(val));
                    s.grudge = Some(Value::Object(gr));
                }
            }
        }
    }
}

/// Resolves a localized player-facing Destiny Perk prompt from `pending_perk_context`.
pub(crate) fn localized_perk_prompt(ctx: &str, locale: &str) -> String {
    let lang = crate::views::Lang::of(locale);
    match ctx {
        "" => lang.pick(
            "Choose a destiny perk.",
            "Chọn một mệnh cách.",
            "选择一项命格。",
        ),
        "birth" => lang.pick(
            "Choose a destiny perk for this new life.",
            "Chọn một thiên mệnh cho kiếp tu hành mới.",
            "为这一世修行选择一项天命。",
        ),
        "heir" | "heir_succession" => lang.pick(
            "Choose a destiny perk for your heir.",
            "Chọn một thiên mệnh cho người kế thừa.",
            "为继承人选择一项天命。",
        ),
        "rebirth" => lang.pick(
            "Choose a destiny perk for your reborn life.",
            "Chọn một thiên mệnh cho kiếp chuyển thế.",
            "为转世新生选择一项天命。",
        ),
        other => other,
    }
    .to_owned()
}

/// Resolves player starting spiritual root element map from `root_id`.
///
/// `"balanced"` (and empty fallback) matches the Title-screen Three-Element Root
/// (`Wood / Fire / Earth` — `moc / hoa / tho`, `views/lifecycle_title.rs:212`).
pub(crate) fn resolve_root_elements(root_id: &str) -> SimResult<Map<String, Value>> {
    let key = root_id.trim();
    let mut m = Map::new();
    match key {
        "" | "balanced" => {
            for el in ["moc", "hoa", "tho"] {
                m.insert(el.to_owned(), json!(50.0));
            }
        }
        "five_elements" => {
            for el in ["kim", "moc", "thuy", "hoa", "tho"] {
                m.insert(el.to_owned(), json!(45.0));
            }
        }
        "dual_earth_wood" => {
            m.insert("tho".to_owned(), json!(65.0));
            m.insert("moc".to_owned(), json!(65.0));
        }
        "dual_fire_wood" => {
            m.insert("hoa".to_owned(), json!(65.0));
            m.insert("moc".to_owned(), json!(65.0));
        }
        "dual_metal_water" => {
            m.insert("kim".to_owned(), json!(65.0));
            m.insert("thuy".to_owned(), json!(65.0));
        }
        "dual_fire_metal" => {
            m.insert("hoa".to_owned(), json!(65.0));
            m.insert("kim".to_owned(), json!(65.0));
        }
        "single_metal" | "single_kim" => {
            m.insert("kim".to_owned(), json!(90.0));
        }
        "single_wood" | "single_moc" => {
            m.insert("moc".to_owned(), json!(90.0));
        }
        "single_water" | "single_thuy" => {
            m.insert("thuy".to_owned(), json!(90.0));
        }
        "single_fire" | "single_hoa" => {
            m.insert("hoa".to_owned(), json!(90.0));
        }
        "single_earth" | "single_tho" => {
            m.insert("tho".to_owned(), json!(90.0));
        }
        el if ELEMENTS.contains(&el) => {
            m.insert(el.to_owned(), json!(85.0));
        }
        other => {
            return Err(SimError::Invariant {
                reason: format!("unknown spirit root id '{other}'"),
            });
        }
    }
    Ok(m)
}

/// Nearest province to `tile` in `reg_cid` (falling back across all provinces, tie-breaking by
/// lowest province ID; `RC16-5B-20`, matching `worldgen_history_events.rs:29-46`).
pub(crate) fn nearest_province_id(
    gd: &GameData,
    tile: [i32; 2],
    reg_cid: u32,
) -> Option<ProvinceId> {
    let mut best_in_reg: Option<(i64, u32)> = None;
    let mut best_any: Option<(i64, u32)> = None;
    for (_, _, pdef) in gd.provinces.iter() {
        let dx = i64::from(pdef.centre[0]) - i64::from(tile[0]);
        let dy = i64::from(pdef.centre[1]) - i64::from(tile[1]);
        let key = (dx * dx + dy * dy, pdef.id);
        if pdef.region_id == reg_cid && best_in_reg.is_none_or(|b| key < b) {
            best_in_reg = Some(key);
        }
        if best_any.is_none_or(|b| key < b) {
            best_any = Some(key);
        }
    }
    best_in_reg
        .or(best_any)
        .and_then(|(_, pid)| ProvinceId::from_u32(pid))
}

/// Seeds deterministic extra friend/rival soft ties among early living NPCs at Y1200.
pub(crate) fn seed_extra_soft_ties(db: &mut WorldDb, rng: &mut GodotPcg32, all_npcs: &[PersonId]) {
    let cap = all_npcs.len().min(300);
    if cap < 20 {
        return;
    }
    for i in 0..40 {
        let (a, b) = (all_npcs[i % cap], all_npcs[(i * 7 + 13) % cap]);
        if a == b || db.tie_by_pair(a, b).is_some() {
            continue;
        }
        let Some(tid) = TieId::from_u32(db.alloc_id("ties")) else {
            continue;
        };
        let (lo, hi) = if a.get() <= b.get() { (a, b) } else { (b, a) };
        let kind = if rng.rand_bounded(2) == 0 {
            "friend"
        } else {
            "rival"
        };
        db.upsert_tie(
            tid,
            TieRecord {
                id: tid.to_string(),
                a: lo.to_string(),
                b: hi.to_string(),
                soft: Some(json!({
                    "kind": kind,
                    "s": 3500,
                    "set": i64::from(crate::worldgen::WORLD_START_YEAR) * 4,
                    "cause": {"kind": "worldgen"}
                })),
                ..TieRecord::default()
            },
        );
    }
}
