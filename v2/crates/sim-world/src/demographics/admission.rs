//! `S4_admission`: sect root admission tests (F20) and seasonal claim allocation (F21).
//!
//! Mirrors `src/gameplay/sects/sect_admission.gd`. Ownership rule: road purity on an
//! unowned element never passes an admission test or scores in intake fill.

use serde_json::Value;
use sim_core::{OrdMap, PersonId, SectId};
use sim_data::{DataVal, GameData, PersonRecord, SectRecord};

const BASE_ELEMENTS: &[&str] = &["kim", "moc", "thuy", "hoa", "tho"];
const EXEMPT_RANKS: &[&str] = &["khach_khanh", "tap_dich"];

/// Admission thresholds matching `sects_members.json:admission`.
#[derive(Debug, Clone)]
pub struct AdmissionConfig {
    pub admit_min: f64,
    pub admit_core: f64,
    pub head_min: f64,
    pub variant_bonus: f64,
    pub kin_bonus: f64,
    pub home_bonus: f64,
    pub convergence_variants: Vec<String>,
}

impl Default for AdmissionConfig {
    fn default() -> Self {
        Self {
            admit_min: 30.0,
            admit_core: 45.0,
            head_min: 50.0,
            variant_bonus: 100.0,
            kin_bonus: 1000.0,
            home_bonus: 500.0,
            convergence_variants: vec!["loi".to_owned(), "am".to_owned(), "hon_don".to_owned()],
        }
    }
}

impl AdmissionConfig {
    /// Loads admission thresholds and `convergence_variants` from `sects_members.json:admission`.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        let Some(adm) = gd.sects_members.config.get("admission") else {
            return cfg;
        };
        if let Some(v) = adm.get("admit_min").and_then(DataVal::as_f64) {
            cfg.admit_min = v;
        }
        if let Some(v) = adm.get("admit_core").and_then(DataVal::as_f64) {
            cfg.admit_core = v;
        }
        if let Some(v) = adm.get("head_min").and_then(DataVal::as_f64) {
            cfg.head_min = v;
        }
        if let Some(v) = adm.get("variant_bonus").and_then(DataVal::as_f64) {
            cfg.variant_bonus = v;
        }
        if let Some(v) = adm.get("kin_bonus").and_then(DataVal::as_f64) {
            cfg.kin_bonus = v;
        }
        if let Some(v) = adm.get("home_bonus").and_then(DataVal::as_f64) {
            cfg.home_bonus = v;
        }
        if let Some(DataVal::List(list)) = adm.get("convergence_variants") {
            let parsed: Vec<String> = list
                .iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect();
            if !parsed.is_empty() {
                cfg.convergence_variants = parsed;
            }
        }
        cfg
    }
}

/// Output of [`allocate_claims`] partitioning the candidate pool.
#[derive(Debug, Default, Clone)]
pub struct AdmissionResult {
    pub admitted: OrdMap<SectId, Vec<PersonId>>,
    pub loose: Vec<PersonId>,
}

fn normalize_elem_id(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    match trimmed.to_ascii_lowercase().as_str() {
        "wood" | "moc" => "moc".to_owned(),
        "fire" | "hoa" => "hoa".to_owned(),
        "earth" | "tho" => "tho".to_owned(),
        "metal" | "kim" => "kim".to_owned(),
        "water" | "thuy" => "thuy".to_owned(),
        "wind" | "phong" => "phong".to_owned(),
        "thunder" | "loi" => "loi".to_owned(),
        "darkness" | "shadow" | "poison" | "am" => "am".to_owned(),
        "light" | "quang" => "quang".to_owned(),
        "ice" | "bang" => "bang".to_owned(),
        "chaos" | "primordial chaos" | "hon_don" => "hon_don".to_owned(),
        other => other.to_owned(),
    }
}

fn collect_norm_elems<'a>(iter: impl Iterator<Item = &'a str>) -> Vec<String> {
    let mut out = Vec::new();
    for raw in iter {
        let id = normalize_elem_id(raw);
        if !id.is_empty() && !out.contains(&id) {
            out.push(id);
        }
    }
    out
}

/// Returns canonical lineage elements of `sect` (`lineage_elements` first — even when explicitly
/// empty in `sect.extras["lineage_elements"]` — then `lineage.elements`, then `leans`; `RC6-03-P2-27`).
#[must_use]
pub fn elements_of(sect: &SectRecord) -> Vec<String> {
    if !sect.lineage_elements.is_empty() {
        return collect_norm_elems(sect.lineage_elements.iter().map(String::as_str));
    }
    if let Some(Value::Array(arr)) = sect.extras.get("lineage_elements") {
        return collect_norm_elems(arr.iter().filter_map(Value::as_str));
    }
    if let Some(Value::Array(arr)) = sect
        .extras
        .get("lineage")
        .and_then(Value::as_object)
        .and_then(|m| m.get("elements"))
    {
        return collect_norm_elems(arr.iter().filter_map(Value::as_str));
    }
    collect_norm_elems(sect.leans.iter().map(String::as_str))
}

/// Returns canonical normalized `accepted_variants` of `sect` (`RC3B-P2-09`).
fn accepted_variants_of(sect: &SectRecord) -> Vec<String> {
    collect_norm_elems(sect.accepted_variants.iter().map(String::as_str))
}

/// Returns `true` when `sect` has no lineage restriction (rule 20d).
#[must_use]
pub fn is_no_lean(sect: &SectRecord) -> bool {
    elements_of(sect).is_empty()
}

/// Owned purity of `id` on `person.linh_can` (`0.0` when unowned; road purity alone never counts).
#[must_use]
pub fn owned_purity(person: &PersonRecord, id: &str) -> f64 {
    let Some(Value::Object(lc)) = person.linh_can.as_ref() else {
        return 0.0;
    };
    let base = lc
        .get("elements")
        .and_then(Value::as_object)
        .and_then(|m| m.get(id))
        .and_then(Value::as_f64)
        .filter(|&v| v > 0.0)
        .or_else(|| {
            lc.get("variants")
                .and_then(Value::as_object)
                .and_then(|m| m.get(id))
                .and_then(Value::as_f64)
                .filter(|&v| v > 0.0)
        });
    let Some(owned) = base else {
        return 0.0;
    };
    let road = lc
        .get("road")
        .and_then(Value::as_object)
        .and_then(|m| m.get(id))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    owned + road
}

/// Outer-disciple admission check (`ngoai_mon`).
#[must_use]
pub fn admits_outer(cfg: &AdmissionConfig, sect: &SectRecord, person: &PersonRecord) -> bool {
    let elems = elements_of(sect);
    admits_outer_elems(cfg, sect, &elems, person)
}

fn admits_outer_elems(
    cfg: &AdmissionConfig,
    sect: &SectRecord,
    elems: &[String],
    person: &PersonRecord,
) -> bool {
    if elems.is_empty() {
        return true;
    }
    for id in elems {
        if BASE_ELEMENTS.contains(&id.as_str()) {
            if owned_purity(person, id) >= cfg.admit_min {
                return true;
            }
        } else if owned_purity(person, id) > 0.0 {
            return true;
        }
    }
    for av in accepted_variants_of(sect) {
        if owned_purity(person, &av) > 0.0 {
            return true;
        }
    }
    false
}

/// Core-rank admission test (`core_ok(base_min, var_min)`).
#[must_use]
pub fn admits_core(
    cfg: &AdmissionConfig,
    sect: &SectRecord,
    person: &PersonRecord,
    base_min: Option<f64>,
    var_min: f64,
) -> bool {
    let elems = elements_of(sect);
    if elems.is_empty() {
        return true;
    }
    let t = base_min.unwrap_or(cfg.admit_core);
    let bases: Vec<&str> = elems
        .iter()
        .map(String::as_str)
        .filter(|e| BASE_ELEMENTS.contains(e))
        .collect();
    let vars: Vec<&str> = elems
        .iter()
        .map(String::as_str)
        .filter(|e| !BASE_ELEMENTS.contains(e))
        .collect();
    let b1 = bases.first().copied().unwrap_or("");
    let passed = if vars.is_empty() {
        !b1.is_empty() && owned_purity(person, b1) >= t
    } else {
        let v1 = vars[0];
        let has_v1 = owned_purity(person, v1) >= var_min;
        if cfg.convergence_variants.iter().any(|cv| cv == v1) {
            (!b1.is_empty() && owned_purity(person, b1) >= t) || has_v1
        } else {
            has_v1
        }
    };
    if passed {
        return true;
    }
    accepted_variants_of(sect)
        .iter()
        .any(|av| owned_purity(person, av) >= var_min)
}

/// Sect-head admission check (`core_ok(head_min, head_min)`).
#[must_use]
pub fn admits_head(cfg: &AdmissionConfig, sect: &SectRecord, person: &PersonRecord) -> bool {
    admits_core(cfg, sect, person, Some(cfg.head_min), cfg.head_min)
}

/// Dispatches admission test by `rank`. Exempt ranks (`khach_khanh`, `tap_dich`) skip root check.
#[must_use]
pub fn admits_for_rank(
    cfg: &AdmissionConfig,
    sect: &SectRecord,
    person: &PersonRecord,
    rank: &str,
) -> bool {
    if EXEMPT_RANKS.contains(&rank) {
        return true;
    }
    match rank {
        "ngoai_mon" => admits_outer(cfg, sect, person),
        "tong_chu" => admits_head(cfg, sect, person),
        _ => admits_core(cfg, sect, person, None, 1.0),
    }
}

/// Returns empty string on pass or a concise refusal string (`"root: needs ..."`).
#[must_use]
pub fn refusal_reason(
    cfg: &AdmissionConfig,
    sect: &SectRecord,
    person: &PersonRecord,
    rank: &str,
) -> String {
    if admits_for_rank(cfg, sect, person, rank) {
        return String::new();
    }
    let elems = elements_of(sect);
    let acc_vars = accepted_variants_of(sect);
    let min_p = if rank == "ngoai_mon" {
        cfg.admit_min as i64
    } else if rank == "tong_chu" {
        cfg.head_min as i64
    } else {
        cfg.admit_core as i64
    };
    let mut parts = Vec::with_capacity(elems.len() + acc_vars.len());
    if rank == "ngoai_mon" || rank == "tap_dich" || rank == "khach_khanh" {
        for e in &elems {
            if BASE_ELEMENTS.contains(&e.as_str()) {
                parts.push(format!("{e} {min_p}"));
            } else {
                parts.push(e.clone());
            }
        }
        for av in &acc_vars {
            if !elems.contains(av) {
                parts.push(av.clone());
            }
        }
    } else {
        // Mirror `sect_admission.gd:178-193`: include `b1` only when `vars` is empty or `v1` is a
        // convergence variant, and append all non-duplicate `accepted_variants`.
        let is_head = rank == "tong_chu";
        let bases: Vec<&String> = elems
            .iter()
            .filter(|e| BASE_ELEMENTS.contains(&e.as_str()))
            .collect();
        let vars: Vec<&String> = elems
            .iter()
            .filter(|e| !BASE_ELEMENTS.contains(&e.as_str()))
            .collect();
        let b1 = bases.first().copied();
        if vars.is_empty() {
            if let Some(b) = b1 {
                parts.push(format!("{b} {min_p}"));
            }
        } else {
            let v1 = vars[0];
            if cfg.convergence_variants.iter().any(|cv| cv == v1)
                && let Some(b) = b1
            {
                parts.push(format!("{b} {min_p}"));
            }
            if is_head {
                parts.push(format!("{v1} {min_p}"));
            } else {
                parts.push(v1.clone());
            }
        }
        for av in &acc_vars {
            if vars.is_empty() || vars[0] != av {
                if is_head {
                    parts.push(format!("{av} {min_p}"));
                } else {
                    parts.push(av.clone());
                }
            }
        }
    }
    format!("root: needs {}", parts.join(" or "))
}

/// Candidate quality score `q` (F21).
#[must_use]
pub fn candidate_q(cfg: &AdmissionConfig, sect: &SectRecord, person: &PersonRecord) -> f64 {
    let elems = elements_of(sect);
    candidate_q_elems(cfg, sect, &elems, person)
}

fn candidate_q_elems(
    cfg: &AdmissionConfig,
    sect: &SectRecord,
    elems: &[String],
    person: &PersonRecord,
) -> f64 {
    if elems.is_empty() {
        let talent = sect
            .recruit_by
            .as_ref()
            .and_then(Value::as_object)
            .and_then(|rb| rb.get("talent"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if talent.is_empty() {
            return 0.0;
        }
        return person
            .thien_phu
            .as_ref()
            .and_then(|tp| tp.get(talent))
            .unwrap_or(0.0);
    }
    let acc_vars = accepted_variants_of(sect);
    let mut best_v = f64::MIN;
    let mut has_v = false;
    for e in elems.iter().chain(acc_vars.iter()) {
        if !BASE_ELEMENTS.contains(&e.as_str()) {
            let p = owned_purity(person, e);
            if p > 0.0 && (!has_v || p > best_v) {
                best_v = p;
                has_v = true;
            }
        }
    }
    if has_v {
        return cfg.variant_bonus + best_v;
    }
    let mut best_b = 0.0_f64;
    for e in elems {
        if BASE_ELEMENTS.contains(&e.as_str()) {
            best_b = best_b.max(owned_purity(person, e));
        }
    }
    best_b
}

/// Full intake score combining `q`, optional kin bonus, and home bonus (F21).
#[must_use]
pub fn candidate_score(
    cfg: &AdmissionConfig,
    sect: &SectRecord,
    person: &PersonRecord,
    is_kin: bool,
    is_home: bool,
) -> f64 {
    let elems = elements_of(sect);
    let rec_kin = sect
        .recruit_by
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|rb| rb.get("kin"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    candidate_score_elems(cfg, sect, &elems, rec_kin, person, is_kin, is_home)
}

fn candidate_score_elems(
    cfg: &AdmissionConfig,
    sect: &SectRecord,
    elems: &[String],
    rec_kin: bool,
    person: &PersonRecord,
    is_kin: bool,
    is_home: bool,
) -> f64 {
    candidate_q_elems(cfg, sect, elems, person)
        + if is_kin && rec_kin {
            cfg.kin_bonus
        } else {
            0.0
        }
        + if is_home { cfg.home_bonus } else { 0.0 }
}

/// Allocates seasonal intake claims across `sects` in order, breaking score ties by numeric [`PersonId`].
#[must_use]
pub fn allocate_claims(
    cfg: &AdmissionConfig,
    sects: &[(SectId, &SectRecord)],
    claims: &OrdMap<SectId, usize>,
    pool: &[(PersonId, &PersonRecord)],
) -> AdmissionResult {
    allocate_claims_with_world(cfg, sects, claims, pool, None)
}

/// Allocates seasonal intake claims using optional `WorldDb` context for territory-based
/// `is_home` and full `kin`-tie checks (`RC03-P2-12`).
#[must_use]
pub fn allocate_claims_with_world(
    cfg: &AdmissionConfig,
    sects: &[(SectId, &SectRecord)],
    claims: &OrdMap<SectId, usize>,
    pool: &[(PersonId, &PersonRecord)],
    world_db: Option<&sim_state::WorldDb>,
) -> AdmissionResult {
    let mut taken = vec![false; pool.len()];
    let mut admitted: OrdMap<SectId, Vec<PersonId>> = OrdMap::new();
    let mut place_holder: OrdMap<String, String> = OrdMap::new();
    let mut place_region: OrdMap<String, String> = OrdMap::new();
    if let Some(db) = world_db {
        for (_, pl) in db.places.iter() {
            if let Some(h) = pl
                .holder
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                place_holder.insert(pl.id.clone(), h.to_owned());
            } else if let Some(t) = pl
                .territory
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                place_holder.insert(pl.id.clone(), t.to_owned());
            }
            if let Some(rid) = pl.region_id.as_deref().filter(|s| !s.is_empty()) {
                place_region.insert(pl.id.clone(), rid.to_owned());
            }
        }
    }

    for &(sid, srec) in sects {
        let want = claims.get(&sid).copied().unwrap_or(0);
        let mut picked = Vec::new();
        if want > 0 {
            let sid_s = sid.to_string();
            let elems = elements_of(srec);
            let rec_kin = srec
                .recruit_by
                .as_ref()
                .and_then(Value::as_object)
                .and_then(|rb| rb.get("kin"))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let mut ranked: Vec<(f64, PersonId, usize)> = Vec::new();
            for (idx, &(pid, prec)) in pool.iter().enumerate() {
                if taken[idx] || !admits_outer_elems(cfg, srec, &elems, prec) {
                    continue;
                }
                let p_home = prec
                    .home_id
                    .as_deref()
                    .filter(|s| !s.is_empty())
                    .or_else(|| prec.location_id.as_deref().filter(|s| !s.is_empty()));
                let is_home = srec
                    .hq_place_id
                    .as_deref()
                    .filter(|s| !s.is_empty())
                    .is_some_and(|hq| p_home == Some(hq))
                    || p_home.is_some_and(|hp| {
                        place_holder.get(hp).is_some_and(|h| h == &sid_s)
                            || place_region
                                .get(hp)
                                .is_some_and(|r| srec.regions.iter().any(|sr| sr == r))
                    });
                let direct_kin = prec
                    .parent_id
                    .as_deref()
                    .is_some_and(|par| srec.members.iter().any(|m| m == par))
                    || prec
                        .co_parent_id
                        .as_deref()
                        .is_some_and(|par| srec.members.iter().any(|m| m == par));
                let tie_kin = !direct_kin
                    && world_db.is_some_and(|db| {
                        db.ties_by_person(pid).iter().any(|&tid| {
                            db.ties.get(tid).is_some_and(|t| {
                                let is_k = t
                                    .pin
                                    .as_ref()
                                    .and_then(Value::as_object)
                                    .is_some_and(|p| p.contains_key("kin"));
                                is_k && crate::ties::ties_ops::other_endpoint(t, pid).is_some_and(
                                    |o| {
                                        let os = o.to_string();
                                        srec.members.iter().any(|m| m == &os)
                                    },
                                )
                            })
                        })
                    });
                let is_kin = direct_kin || tie_kin;
                let sc = candidate_score_elems(cfg, srec, &elems, rec_kin, prec, is_kin, is_home);
                ranked.push((sc, pid, idx));
            }
            ranked.sort_by(|a, b| b.0.total_cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
            for (_, pid, idx) in ranked.into_iter().take(want) {
                taken[idx] = true;
                picked.push(pid);
            }
        }
        admitted.insert(sid, picked);
    }

    let loose = pool
        .iter()
        .enumerate()
        .filter_map(|(i, &(pid, _))| (!taken[i]).then_some(pid))
        .collect();
    AdmissionResult { admitted, loose }
}
