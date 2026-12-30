//! Custom Birth (`tu_dinh`) validation, Fated (`thien_dinh`) pre-spawn root resolution,
//! start-node / manual / compatible-sect selection, and Turn-1 Birth Destiny Perk seeding.
//!
//! Extracted from `lifecycle_new_game.rs` (`RC-W1E-01`) so every `sim-session` module stays
//! comfortably under the `<= 780` LOC hard cap.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, IdKey, OrdMap, PlaceId, SectId};
use sim_data::{CongPhapTemplateDef, DataVal, GameData, PersonRecord};
use sim_rules::dao::{RootState, VariantMeta};
use sim_state::{SessionState, WorldDb};

use crate::worldgen::{WorldGenOptions, normalize_birth_mode, roll_npc_linh_can_with_variants};

/// Static canonical 8-variant fallback table used only when `GameData` has no loaded
/// `character_elements.variants` (e.g. minimal fallback worlds).
const FALLBACK_VARIANTS: &[(&str, bool, &[&str])] = &[
    ("phong", true, &[]),
    ("huyet", true, &[]),
    ("hu_khong", true, &[]),
    ("loi", false, &["hoa", "kim"]),
    ("am", false, &["tho", "thuy"]),
    ("hon_don", false, &["moc", "hoa", "tho", "kim", "thuy"]),
    ("quang", false, &["hoa"]),
    ("bang", false, &["thuy"]),
];

/// Optional custom-birth (`tu_dinh`) overrides threaded into `spawn_player` before selecting
/// `start_node`, starting sect compatibility, and starter `cong_phap` (`T-027` / `RC24-016`).
#[derive(Debug, Clone, Default)]
pub(crate) struct CustomBirthSpec<'a> {
    pub(crate) talents: Option<&'a BTreeMap<String, f64>>,
    pub(crate) purities: Option<&'a BTreeMap<String, f64>>,
    pub(crate) variants: Option<&'a [String]>,
}

impl CustomBirthSpec<'_> {
    pub(crate) fn has_custom_variants(&self) -> bool {
        self.variants.is_some_and(|v| {
            v.iter().any(|raw| {
                let vk = raw.trim();
                !vk.is_empty() && !vk.starts_with("__")
            })
        })
    }
}

/// Applies optional custom-birth (`tu_dinh`) talents onto `tp`.
pub(crate) fn apply_custom_talents(
    tp: &mut sim_data::ThienPhuRecord,
    custom_talents: Option<&BTreeMap<String, f64>>,
) {
    let Some(talents) = custom_talents.filter(|m| !m.is_empty()) else {
        return;
    };
    for (k, &v) in talents {
        if !v.is_finite() {
            continue;
        }
        let clamped = v.clamp(1.0, 100.0);
        match k.trim().to_ascii_lowercase().as_str() {
            "ngo_tinh" => tp.ngo_tinh = clamped,
            "can_cot" | "the_chat" => tp.can_cot = clamped,
            "than_hon" => tp.than_hon = clamped,
            "khi_van" => tp.khi_van = clamped,
            "dao_tam" | "tam_tinh" => tp.dao_tam = clamped,
            "mi_luc" => tp.mi_luc = clamped,
            "nghi_luc" => tp.nghi_luc = clamped,
            _ => {}
        }
    }
}

fn linh_can_cfg_bounds(gd: Option<&GameData>) -> (f64, f64, f64, usize) {
    let cfg = gd.and_then(|d| d.character_attributes.sections.get("linh_can"));
    let p_min = cfg
        .and_then(|c| c.get("purity_min"))
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0);
    let p_max = cfg
        .and_then(|c| c.get("purity_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0)
        .max(p_min);
    let p_mean = cfg
        .and_then(|c| c.get("purity_mean"))
        .and_then(DataVal::as_f64)
        .unwrap_or(50.0)
        .clamp(p_min, p_max);
    let void_max = cfg
        .and_then(|c| c.get("void_max_elements"))
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .max(0) as usize;
    (p_min, p_max, p_mean, void_max)
}

/// Applies validated custom purities/variants onto `base_lc`, stamps canonical `"rolled"` and
/// `"declined"` lists, and recomputes derived variant purities via [`RootState::recompute_derived`].
pub(crate) fn build_custom_linh_can(
    base_lc: Option<&Value>,
    gd: Option<&GameData>,
    custom_purities: Option<&BTreeMap<String, f64>>,
    custom_variants: Option<&[String]>,
) -> Value {
    let (p_min, p_max, p_mean, void_max) = linh_can_cfg_bounds(gd);
    let mut lc_obj = base_lc
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    if let Some(purities) = custom_purities.filter(|m| !m.is_empty()) {
        let mut el_map = Map::new();
        for (k, &v) in purities {
            let ek = k.trim().to_ascii_lowercase();
            if matches!(ek.as_str(), "kim" | "moc" | "thuy" | "hoa" | "tho")
                && v.is_finite()
                && v > 0.0
            {
                el_map.insert(ek, json!(v.clamp(p_min, p_max)));
            }
        }
        if !el_map.is_empty() {
            lc_obj.insert("elements".to_owned(), Value::Object(el_map));
        }
    }
    lc_obj
        .entry("elements".to_owned())
        .or_insert_with(|| json!({}));
    lc_obj.entry("road".to_owned()).or_insert_with(|| json!({}));

    let elem_purity = |key: &str| -> f64 {
        lc_obj
            .get("elements")
            .and_then(Value::as_object)
            .and_then(|m| m.get(key))
            .and_then(Value::as_f64)
            .filter(|&v| v > 0.0)
            .unwrap_or(0.0)
    };
    let elem_count = lc_obj
        .get("elements")
        .and_then(Value::as_object)
        .map_or(0, |m| {
            m.values()
                .filter(|v| v.as_f64().is_some_and(|n| n > 0.0))
                .count()
        });

    let requested: BTreeSet<String> = custom_variants
        .unwrap_or(&[])
        .iter()
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && !s.starts_with("__"))
        .collect();

    let mut v_map = Map::new();
    let mut rolled: Vec<Value> = Vec::new();
    let mut declined: Vec<Value> = Vec::new();

    if let Some(data) = gd.filter(|d| !d.character_elements.variants.is_empty()) {
        for vd in &data.character_elements.variants {
            let Some(vid) = vd.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            let origin = vd.get("origin").and_then(DataVal::as_str).unwrap_or("");
            let is_innate = origin == "innate";
            let qualifies = if is_innate {
                vid != "hu_khong" || elem_count <= void_max
            } else {
                let reqs: Vec<&str> = vd
                    .get("requires")
                    .and_then(DataVal::as_list)
                    .map(|l| l.iter().filter_map(DataVal::as_str).collect())
                    .unwrap_or_default();
                !reqs.is_empty() && reqs.iter().all(|r| elem_purity(r) > 0.0)
            };
            if !qualifies {
                continue;
            }
            rolled.push(Value::String(vid.to_owned()));
            if requested.contains(vid) {
                let seed_val = if is_innate { p_mean } else { 1.0 };
                v_map.insert(vid.to_owned(), json!(seed_val));
            } else {
                declined.push(Value::String(vid.to_owned()));
            }
        }
        if !v_map.is_empty() {
            let mut rs = RootState::default();
            if let Some(els) = lc_obj.get("elements").and_then(Value::as_object) {
                for (k, v) in els {
                    if let Some(n) = v.as_f64() {
                        rs.elements.insert(k.clone(), n);
                    }
                }
            }
            for (k, v) in &v_map {
                if let Some(n) = v.as_f64() {
                    rs.variants.insert(k.clone(), n);
                }
            }
            rs.recompute_derived(&VariantMeta::from_game_data(data));
            v_map = rs
                .variants
                .iter()
                .map(|(k, &v)| (k.clone(), json!(v)))
                .collect();
        }
    } else {
        for &(vid, is_innate, reqs) in FALLBACK_VARIANTS {
            let qualifies = if is_innate {
                vid != "hu_khong" || elem_count <= void_max
            } else {
                !reqs.is_empty() && reqs.iter().all(|r| elem_purity(r) > 0.0)
            };
            if !qualifies {
                continue;
            }
            rolled.push(Value::String(vid.to_owned()));
            if requested.contains(vid) {
                let seed_val = if is_innate {
                    p_mean
                } else {
                    let mut prod = 1.0_f64;
                    for r in reqs {
                        prod *= elem_purity(r);
                    }
                    sim_core::gmath::round(
                        0.8 * sim_core::gmath::pow(prod, 1.0 / (reqs.len() as f64)),
                    )
                    .max(1.0)
                };
                v_map.insert(vid.to_owned(), json!(seed_val));
            } else {
                declined.push(Value::String(vid.to_owned()));
            }
        }
    }

    lc_obj.insert("variants".to_owned(), Value::Object(v_map));
    lc_obj.insert("rolled".to_owned(), Value::Array(rolled));
    lc_obj.insert("declined".to_owned(), Value::Array(declined));
    Value::Object(lc_obj)
}

/// Applies optional custom-birth (`tu_dinh`) talents, validated root purities, and variant roots
/// to `person` (used by minimal-fallback worldgen and Continue-mode Rebirth).
pub(crate) fn apply_custom_birth_to_person(
    person: &mut PersonRecord,
    gd: Option<&GameData>,
    custom_talents: Option<&BTreeMap<String, f64>>,
    custom_purities: Option<&BTreeMap<String, f64>>,
    custom_variants: Option<&[String]>,
) {
    if custom_talents.is_some_and(|m| !m.is_empty()) {
        let tp = person
            .thien_phu
            .get_or_insert_with(sim_data::ThienPhuRecord::default);
        apply_custom_talents(tp, custom_talents);
    }
    person.linh_can = Some(build_custom_linh_can(
        person.linh_can.as_ref(),
        gd,
        custom_purities,
        custom_variants,
    ));
}

/// Resolves the player's pre-spawn `linh_can` JSON before `start_node`, sect, and manual picks:
/// - Custom Birth (`tu_dinh`): builds validated custom roots with `rolled`/`declined`.
/// - Fated (`thien_dinh`): rolls deterministic seed-driven random roots via `roll_npc_linh_can_with_variants`.
/// - Legacy/preset fallback (`None`, `"random"`, `"natural"`, etc.): uses `preset_root_els`.
pub(crate) fn resolve_player_linh_can(
    gd: &GameData,
    db: &WorldDb,
    opts: &WorldGenOptions,
    preset_root_els: &Map<String, Value>,
    home_place: Option<&str>,
    custom_birth: Option<&CustomBirthSpec<'_>>,
    rng: &mut GodotPcg32,
) -> Value {
    let base_preset = json!({
        "elements": Value::Object(preset_root_els.clone()),
        "variants": {},
        "road": {},
    });
    let norm_bm = opts.birth_mode.as_deref().and_then(normalize_birth_mode);
    if norm_bm.as_deref() == Some("tu_dinh") {
        let purities = custom_birth.and_then(|cb| cb.purities);
        let variants = custom_birth.and_then(|cb| cb.variants);
        return build_custom_linh_can(Some(&base_preset), Some(gd), purities, variants);
    }
    if norm_bm.as_deref() == Some("thien_dinh") {
        return roll_npc_linh_can_with_variants(gd, db, home_place, rng);
    }
    base_preset
}

fn linh_can_purity(linh_can: &Value, key: &str) -> f64 {
    linh_can
        .get("elements")
        .and_then(|m| m.get(key))
        .and_then(Value::as_f64)
        .filter(|&v| v > 0.0)
        .or_else(|| {
            linh_can
                .get("variants")
                .and_then(|m| m.get(key))
                .and_then(Value::as_f64)
                .filter(|&v| v > 0.0)
        })
        .unwrap_or(0.0)
}

/// Selects `(start_node, primary_key, strongest_base_el)` from the player's resolved `linh_can`.
///
/// When `prefer_custom_variants` is `true`, owned variants with a Dao Do start node take priority
/// over base elements (so `quang`, `am`, asymmetric `loi`, and `phong` always route to their own
/// variant start node and starter manual, falling back to `strongest_base_el` only if no owned
/// variant has a start node such as `huyet` or `hu_khong`).
pub(crate) fn select_player_start_and_elements(
    gd: &GameData,
    linh_can: &Value,
    prefer_custom_variants: bool,
) -> (Option<u32>, String, String) {
    const CYCLE: [&str; 5] = ["moc", "hoa", "tho", "kim", "thuy"];
    let mut strongest_base = "moc".to_owned();
    let mut best_base_p = -1.0_f64;
    for el in CYCLE {
        let p = linh_can_purity(linh_can, el);
        if p > best_base_p {
            best_base_p = p;
            strongest_base = el.to_owned();
        }
    }

    let ordered_var_keys = |vars: &Map<String, Value>| -> Vec<String> {
        let mut out = Vec::new();
        for vd in &gd.character_elements.variants {
            if let Some(vid) = vd.get("id").and_then(DataVal::as_str)
                && vars.contains_key(vid)
                && !out.iter().any(|k| k == vid)
            {
                out.push(vid.to_owned());
            }
        }
        let mut extra: Vec<String> = vars
            .keys()
            .filter(|k| !out.iter().any(|x| x == *k))
            .cloned()
            .collect();
        extra.sort();
        out.extend(extra);
        out
    };

    let mut primary_key = strongest_base.clone();
    if let Some(vars) = linh_can.get("variants").and_then(Value::as_object) {
        let var_keys = ordered_var_keys(vars);
        if prefer_custom_variants {
            let mut best_var_p = -1.0_f64;
            let mut best_var: Option<String> = None;
            for vk in var_keys {
                if !gd.dao_do_map.starts.contains_key(&vk) {
                    continue;
                }
                let p = linh_can_purity(linh_can, &vk);
                if p > 0.0 && p > best_var_p {
                    best_var_p = p;
                    best_var = Some(vk);
                }
            }
            if let Some(chosen) = best_var {
                primary_key = chosen;
            }
        } else {
            let mut best_p = if gd.dao_do_map.starts.contains_key(&strongest_base) {
                best_base_p
            } else {
                -1.0
            };
            for vk in var_keys {
                if !gd.dao_do_map.starts.contains_key(&vk) {
                    continue;
                }
                let p = linh_can_purity(linh_can, &vk);
                if p > best_p {
                    best_p = p;
                    primary_key = vk;
                }
            }
        }
    }

    let start_node = gd
        .dao_do_map
        .starts
        .get(&primary_key)
        .or_else(|| gd.dao_do_map.starts.get(&strongest_base))
        .or_else(|| gd.dao_do_map.starts.values().next())
        .copied();
    (start_node, primary_key, strongest_base)
}

/// Picks the best starter `cong_phap` main manual matching `target_tier` and resolved `linh_can`.
pub(crate) fn select_starter_cong_phap<'a>(
    gd: &'a GameData,
    target_tier: u32,
    linh_can: &Value,
    primary_key: &str,
    strongest_base_el: &str,
) -> Option<&'a CongPhapTemplateDef> {
    let matches_key = |t: &CongPhapTemplateDef, key: &str| {
        t.names
            .as_list()
            .is_some_and(|l| l.iter().any(|v| v.as_str() == Some(key)))
    };
    let all_owned = |t: &CongPhapTemplateDef| {
        t.names.as_list().is_some_and(|l| {
            !l.is_empty()
                && l.iter().all(|v| {
                    v.as_str()
                        .is_some_and(|k| linh_can_purity(linh_can, k) > 0.0)
                })
        })
    };
    let find_tpl = |pred: &dyn Fn(&CongPhapTemplateDef) -> bool| {
        gd.items_cong_phap
            .templates
            .iter()
            .find(|(_, _, t)| pred(t))
            .map(|(_, _, t)| t)
    };
    find_tpl(&|t| {
        t.tech_kind == "main"
            && t.tier == target_tier
            && matches_key(t, primary_key)
            && all_owned(t)
    })
    .or_else(|| {
        find_tpl(&|t| {
            t.tech_kind == "main"
                && t.tier == target_tier
                && matches_key(t, strongest_base_el)
                && all_owned(t)
        })
    })
    .or_else(|| {
        find_tpl(&|t| t.tech_kind == "main" && t.tier == target_tier && matches_key(t, primary_key))
    })
    .or_else(|| {
        find_tpl(&|t| {
            t.tech_kind == "main" && t.tier == target_tier && matches_key(t, strongest_base_el)
        })
    })
    .or_else(|| find_tpl(&|t| t.tech_kind == "main" && t.tier == target_tier))
    .or_else(|| find_tpl(&|t| t.tech_kind == "main" && matches_key(t, primary_key)))
    .or_else(|| find_tpl(&|t| t.tech_kind == "main" && matches_key(t, strongest_base_el)))
    .or_else(|| find_tpl(&|t| t.tech_kind == "main"))
    .or_else(|| {
        gd.items_cong_phap
            .templates
            .iter()
            .next()
            .map(|(_, _, t)| t)
    })
}

/// Bundled arguments for [`resolve_or_pick_starting_sect`] (zero `#[allow]`).
pub(crate) struct StartingSectPickArgs<'a> {
    pub(crate) gd: &'a GameData,
    pub(crate) db: &'a WorldDb,
    pub(crate) home_pool: &'a [PlaceId],
    pub(crate) sect_key_to_id: &'a OrdMap<String, SectId>,
    pub(crate) initial_home: Option<PlaceId>,
    pub(crate) linh_can: &'a Value,
    pub(crate) explicit_raw: Option<&'a str>,
}

/// Resolves an explicit player-selected starting sect (`T-028`) or falls back to a compatible
/// active starting sect for the player's resolved `linh_can`.
pub(crate) fn resolve_or_pick_starting_sect(
    args: &StartingSectPickArgs<'_>,
    rng: &mut GodotPcg32,
) -> (Option<SectId>, Option<String>) {
    if let Some((sid, place)) =
        resolve_explicit_starting_sect(args.db, args.sect_key_to_id, args.explicit_raw)
    {
        return (Some(sid), place);
    }
    pick_compatible_starting_sect(
        args.gd,
        args.db,
        args.home_pool,
        args.sect_key_to_id,
        args.initial_home,
        args.linh_can,
        rng,
    )
}

/// Parses a numeric starting sect ID (`"s1"`, `"S1"`, `"s01"`) strictly rejecting signs (`"s+1"`)
/// and zero (`"s0"`) so validation and worldgen resolution agree (`RC-W6AR4-06`).
pub(crate) fn parse_starting_sect_numeric_id(raw: &str) -> Option<SectId> {
    let digits = raw.strip_prefix('s').or_else(|| raw.strip_prefix('S'))?;
    if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    digits.parse::<u32>().ok().and_then(SectId::from_u32)
}

/// Resolves an explicit player-selected starting sect key or `s<N>` ID (`T-028`) and its HQ place.
/// Returns `None` when absent, `"auto"`/`"random"`, or not matching an active sect.
pub(crate) fn resolve_explicit_starting_sect(
    db: &WorldDb,
    sect_key_to_id: &OrdMap<String, SectId>,
    raw_opt: Option<&str>,
) -> Option<(SectId, Option<String>)> {
    let raw = raw_opt.map(str::trim).filter(|s| {
        !s.is_empty() && !s.eq_ignore_ascii_case("auto") && !s.eq_ignore_ascii_case("random")
    })?;
    let sid = sect_key_to_id
        .get(&raw.to_owned())
        .copied()
        .or_else(|| {
            sect_key_to_id
                .iter()
                .find(|(k, _)| k.eq_ignore_ascii_case(raw))
                .map(|(_, &id)| id)
        })
        .or_else(|| parse_starting_sect_numeric_id(raw))
        .filter(|&id| {
            db.sects
                .get(id)
                .is_some_and(|s| s.status.as_deref() == Some("active"))
        })?;
    let sid_str = sid.to_string();
    let place = db
        .sects
        .get(sid)
        .and_then(|s| s.hq_place_id.clone())
        .or_else(|| {
            db.places.iter().find_map(|(lid, pl)| {
                (pl.holder.as_ref().and_then(Value::as_str) == Some(sid_str.as_str()))
                    .then(|| format!("l{}", lid.get()))
            })
        });
    Some((sid, place))
}

/// Picks an active starting sect (and its seat place) compatible with the player's resolved `linh_can`.
pub(crate) fn pick_compatible_starting_sect(
    gd: &GameData,
    db: &WorldDb,
    home_pool: &[PlaceId],
    sect_key_to_id: &OrdMap<String, SectId>,
    initial_home: Option<PlaceId>,
    linh_can: &Value,
    rng: &mut GodotPcg32,
) -> (Option<SectId>, Option<String>) {
    use sim_world::demographics::admission::{AdmissionConfig, admits_outer, is_no_lean};
    let admit_cfg = AdmissionConfig::from_game_data(gd);
    let probe = PersonRecord {
        linh_can: Some(linh_can.clone()),
        ..PersonRecord::default()
    };
    let seat_of = |lid: PlaceId| -> Option<SectId> {
        db.places
            .get(lid)
            .and_then(|pl| pl.holder.as_ref().and_then(Value::as_str))
            .and_then(|s| s.parse::<SectId>().ok())
            .filter(|&sid| {
                db.sects
                    .get(sid)
                    .is_some_and(|s| s.status.as_deref() == Some("active"))
            })
    };
    let is_admitted = |sid: SectId| {
        db.sects.get(sid).is_some_and(|s| {
            s.status.as_deref() == Some("active") && admits_outer(&admit_cfg, s, &probe)
        })
    };
    let is_affinity = |sid: SectId| {
        db.sects.get(sid).is_some_and(|s| {
            s.status.as_deref() == Some("active")
                && !is_no_lean(s)
                && admits_outer(&admit_cfg, s, &probe)
        })
    };

    if let Some(hl) = initial_home
        && let Some(sid) = seat_of(hl)
        && is_affinity(sid)
    {
        return (Some(sid), Some(format!("l{}", hl.get())));
    }
    let affinity_seats: Vec<(SectId, PlaceId)> = home_pool
        .iter()
        .filter_map(|&lid| {
            seat_of(lid)
                .filter(|&sid| is_affinity(sid))
                .map(|sid| (sid, lid))
        })
        .collect();
    if !affinity_seats.is_empty() {
        let (sid, lid) = affinity_seats[rng.rand_bounded(affinity_seats.len() as u32) as usize];
        return (Some(sid), Some(format!("l{}", lid.get())));
    }
    if let Some(hl) = initial_home
        && let Some(sid) = seat_of(hl)
        && is_admitted(sid)
    {
        return (Some(sid), Some(format!("l{}", hl.get())));
    }
    let admitted_seats: Vec<(SectId, PlaceId)> = home_pool
        .iter()
        .filter_map(|&lid| {
            seat_of(lid)
                .filter(|&sid| is_admitted(sid))
                .map(|sid| (sid, lid))
        })
        .collect();
    if !admitted_seats.is_empty() {
        let (sid, lid) = admitted_seats[rng.rand_bounded(admitted_seats.len() as u32) as usize];
        return (Some(sid), Some(format!("l{}", lid.get())));
    }
    let fallback_active = |pred: &dyn Fn(SectId) -> bool| -> Vec<SectId> {
        sect_key_to_id
            .values()
            .copied()
            .filter(|&sid| pred(sid))
            .collect()
    };
    let pool = {
        let p = fallback_active(&is_affinity);
        if !p.is_empty() {
            p
        } else {
            let p2 = fallback_active(&is_admitted);
            if !p2.is_empty() {
                p2
            } else {
                fallback_active(&|sid| {
                    db.sects
                        .get(sid)
                        .is_some_and(|s| s.status.as_deref() == Some("active"))
                })
            }
        }
    };
    let chosen = (!pool.is_empty()).then(|| pool[rng.rand_bounded(pool.len() as u32) as usize]);
    let place = chosen
        .and_then(|sid| db.sects.get(sid))
        .and_then(|s| s.hq_place_id.clone())
        .or_else(|| initial_home.map(|l| format!("l{}", l.get())));
    (chosen, place)
}

/// Seeds the Turn-1 Birth Destiny Perk (*Thiên Mệnh*) ceremony on `session.pending_perk_offer`
/// for mortal `Command::NewGame` runs (`T-027` / `RC24-017`).
pub(crate) fn seed_birth_perk_offer(
    gd: &GameData,
    session: &mut SessionState,
    parsed_seed: u64,
    birth_mode: Option<&str>,
) {
    if session.player_id.is_empty() {
        return;
    }
    let Some(list) = gd
        .character_edges
        .sections
        .get("perks")
        .and_then(DataVal::as_list)
    else {
        return;
    };
    let mut seen = BTreeSet::new();
    let all_perks: Vec<String> = list
        .iter()
        .filter_map(|entry| entry.get("id").and_then(DataVal::as_str))
        .filter(|id| !id.is_empty() && seen.insert((*id).to_owned()))
        .map(str::to_owned)
        .collect();
    if all_perks.is_empty() {
        return;
    }
    let picks = if birth_mode == Some("tu_dinh") {
        all_perks
    } else {
        let want = gd
            .character_edges
            .sections
            .get("player")
            .and_then(|p| p.get("perk_choices"))
            .and_then(DataVal::as_i64)
            .unwrap_or(3)
            .max(1) as usize;
        let mut pool = all_perks;
        let mut rng = GodotPcg32::keyed_str(&format!(
            "{parsed_seed}:birth_perk_offer:{}",
            session.player_id
        ));
        let mut drawn = Vec::with_capacity(want.min(pool.len()));
        for _ in 0..want.min(pool.len()) {
            let idx = rng.rand_bounded(pool.len() as u32) as usize;
            drawn.push(pool.remove(idx));
        }
        drawn
    };
    if picks.is_empty() {
        return;
    }
    session.pending_perk_offer.clear();
    session.pending_perk_offer.push(json!({
        "offer_id": format!("birth_{parsed_seed}_{}", session.player_id),
        "root_id": session.player_id.clone(),
        "options": picks,
        "resumed": false,
    }));
    session.pending_perk_context = "birth".to_owned();
}
